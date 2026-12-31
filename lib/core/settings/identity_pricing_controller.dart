import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:classico_pro/core/config/app_config.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/operations/auth_controller.dart';
import 'package:classico_pro/core/operations/gaming_rooms_controller.dart';
import 'package:classico_pro/core/operations/operations_providers.dart';
import 'package:classico_pro/core/security/device_session_auth_service.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

class IdentityPricingState {
  const IdentityPricingState({
    this.isLoading = false,
    this.businessName = 'Classico Pro',
    this.logoPath,
    this.logoHash,
    this.pricingTypes = const <DevicePricingTypeRow>[],
    this.errorMessage,
  });

  final bool isLoading;
  final String businessName;
  final String? logoPath;
  final String? logoHash;
  final List<DevicePricingTypeRow> pricingTypes;
  final String? errorMessage;

  IdentityPricingState copyWith({
    bool? isLoading,
    String? businessName,
    String? logoPath,
    bool clearLogo = false,
    String? logoHash,
    List<DevicePricingTypeRow>? pricingTypes,
    String? errorMessage,
    bool clearError = false,
  }) => IdentityPricingState(
    isLoading: isLoading ?? this.isLoading,
    businessName: businessName ?? this.businessName,
    logoPath: clearLogo ? null : (logoPath ?? this.logoPath),
    logoHash: clearLogo ? null : (logoHash ?? this.logoHash),
    pricingTypes: pricingTypes ?? this.pricingTypes,
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
  );
}

/// Manages business identity, local resized logo file (zero Base64 in DB!),
/// and full dynamic CRUD for `device_pricing_types` (`PS4/PS5 Single/Multi` +
/// custom types).
class IdentityPricingController extends Notifier<IdentityPricingState> {
  static const Uuid _uuid = Uuid();

  @override
  IdentityPricingState build() => const IdentityPricingState();

  AppDatabase get _db => ref.read(appDatabaseProvider);
  StaffSession? get _staff => ref.read(activeStaffSessionProvider);

  Future<void> refresh() async {
    final StaffSession? session = _staff;
    if (session == null) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await ref
          .read(invoiceSettlementServiceProvider)
          .ensureDefaultPricingTypes(session.tenantId);
      final TenantRow? tenant = await (_db.select(
        _db.tenants,
      )..where(($TenantsTable t) => t.id.equals(session.tenantId))).getSingleOrNull();
      final List<DevicePricingTypeRow> types =
          await (_db.select(_db.devicePricingTypes)
                ..where(
                  ($DevicePricingTypesTable t) =>
                      t.tenantId.equals(session.tenantId) & t.deletedAt.isNull(),
                )
                ..orderBy(<OrderingTerm Function($DevicePricingTypesTable)>[
                  ($DevicePricingTypesTable t) => OrderingTerm.asc(t.sortOrder),
                  ($DevicePricingTypesTable t) => OrderingTerm.asc(t.name),
                ]))
              .get();
      if (!ref.mounted) return;
      state = IdentityPricingState(
        isLoading: false,
        businessName: tenant?.businessName ?? session.businessName,
        logoPath: tenant?.logoObjectKey,
        logoHash: tenant?.logoContentHash,
        pricingTypes: types,
      );
    } on Exception catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'تعذر تحميل إعدادات الهوية والتسعير: $e',
      );
    }
  }

  Future<String?> updateBusinessName(String name) async {
    final StaffSession? session = _staff;
    if (session == null || !session.isAdmin) {
      return 'تعديل اسم النشاط متاح للمدير فقط.';
    }
    final String clean = name.trim();
    if (clean.length < 2) return 'اسم النشاط قصير جداً.';
    await (_db.update(_db.tenants)
          ..where(($TenantsTable t) => t.id.equals(session.tenantId)))
        .write(
      TenantsCompanion(
        businessName: Value<String>(clean),
        updatedAt: Value<DateTime>(DateTime.now().toUtc()),
      ),
    );
    await _db.accountingDao.insertAuditLog(
      AuditLogsCompanion.insert(
        id: _uuid.v4(),
        tenantId: session.tenantId,
        actorUserId: Value<String?>(session.userId),
        action: 'identity_name_updated',
        entityType: 'tenants',
        summary: Value<String>('تحديث اسم النشاط إلى: $clean'),
        createdAt: Value<DateTime>(DateTime.now().toUtc()),
      ),
    );
    await refresh();
    await ref.read(authProvider.notifier).hydrate();
    await _pushBusinessNameRemote(session.tenantId, clean);
    return null;
  }

  /// Best-effort sync of business name to Supabase `tenants` so linked devices
  /// receive the updated header/invoice name. Local save always succeeds offline.
  Future<void> _pushBusinessNameRemote(String tenantId, String name) async {
    if (!AppConfig.isCloudConfigured) return;
    try {
      final DeviceSessionToken? token = await ref
          .read(deviceSessionAuthProvider)
          .readCachedSession();
      if (token == null || token.accessToken.isEmpty) return;
      final Uri uri = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/tenants?id=eq.$tenantId',
      );
      await http
          .patch(
            uri,
            headers: <String, String>{
              'apikey': AppConfig.supabaseAnonKey,
              'Authorization': 'Bearer ${token.accessToken}',
              'Content-Type': 'application/json',
              'Prefer': 'return=minimal',
            },
            body: jsonEncode(<String, Object?>{'business_name': name}),
          )
          .timeout(const Duration(seconds: 8));
    } on Object {
      // Offline or subordinate device; local update remains authoritative.
    }
  }

  /// Opens the native file picker on Windows/Android and imports the chosen logo.
  Future<String?> pickAndImportLogo() async {
    final StaffSession? session = _staff;
    if (session == null || !session.isAdmin) {
      return 'تغيير الشعار متاح للمدير فقط.';
    }
    try {
      const XTypeGroup group = XTypeGroup(
        label: 'Images',
        extensions: <String>['png', 'jpg', 'jpeg', 'webp'],
      );
      final XFile? picked = await openFile(acceptedTypeGroups: <XTypeGroup>[group]);
      if (picked == null) return null; // User cancelled.
      return await importLogoFromPath(picked.path);
    } on Exception catch (e) {
      return 'تعذر فتح متصفح الملفات: $e';
    }
  }

  /// Removes any custom brand logo and reverts app + printed receipts to the
  /// bundled default logo (`BrandAssets.appIconPath`).
  Future<String?> resetLogoToDefault() async {
    final StaffSession? session = _staff;
    if (session == null || !session.isAdmin) {
      return 'إعادة ضبط الشعار متاحة للمدير فقط.';
    }
    try {
      final String? oldPath = state.logoPath;
      if (oldPath != null && oldPath.isNotEmpty) {
        final File oldFile = File(oldPath);
        if (oldFile.existsSync()) await oldFile.delete();
      }
      await (_db.update(_db.tenants)
            ..where(($TenantsTable t) => t.id.equals(session.tenantId)))
          .write(
        TenantsCompanion(
          logoObjectKey: const Value<String?>(null),
          logoContentHash: const Value<String?>(null),
          updatedAt: Value<DateTime>(DateTime.now().toUtc()),
        ),
      );
      await _db.accountingDao.insertAuditLog(
        AuditLogsCompanion.insert(
          id: _uuid.v4(),
          tenantId: session.tenantId,
          actorUserId: Value<String?>(session.userId),
          action: 'identity_logo_reset',
          entityType: 'tenants',
          summary: const Value<String>('إعادة تعيين الشعار إلى الشعار الافتراضي'),
          createdAt: Value<DateTime>(DateTime.now().toUtc()),
        ),
      );
      state = state.copyWith(clearLogo: true);
      await refresh();
      return null;
    } on Exception catch (e) {
      return 'تعذر إعادة الشعار الافتراضي: $e';
    }
  }

  /// Resizes logo inside `Isolate.run` (`≤512px`, PNG — honest format since
  /// `image 4.3.0` supports WebP decode only) and stores the file path + SHA-256
  /// hash without putting Base64 blobs into SQLite/Postgres!
  Future<String?> importLogoFromPath(String sourcePath) async {
    final StaffSession? session = _staff;
    if (session == null || !session.isAdmin) {
      return 'تغيير الشعار متاح للمدير فقط.';
    }
    final File src = File(sourcePath.trim());
    if (!src.existsSync()) return 'ملف الصورة غير موجود.';
    try {
      final Uint8List rawBytes = await src.readAsBytes();
      if (rawBytes.length > 5 * 1024 * 1024) {
        return 'حجم الصورة يتجاوز الحد الأقصى (5 ميجابايت).';
      }
      final Uint8List processed = await Isolate.run<Uint8List>(() {
        final img.Image? decoded = img.decodeImage(rawBytes);
        if (decoded == null) {
          throw const FormatException('تعذر قراءة ملف الصورة.');
        }
        final img.Image resized = (decoded.width > 512 || decoded.height > 512)
            ? img.copyResize(
                decoded,
                width: decoded.width >= decoded.height ? 512 : null,
                height: decoded.height > decoded.width ? 512 : null,
              )
            : decoded;
        return Uint8List.fromList(img.encodePng(resized, level: 7));
      });
      final String hash = sha256.convert(processed).toString();
      final Directory support = await getApplicationSupportDirectory();
      final Directory logoDir = Directory(
        p.join(support.path, 'media', session.tenantId),
      );
      if (!logoDir.existsSync()) await logoDir.create(recursive: true);
      final File target = File(p.join(logoDir.path, 'brand_logo.png'));
      await target.writeAsBytes(processed, flush: true);

      await (_db.update(_db.tenants)
            ..where(($TenantsTable t) => t.id.equals(session.tenantId)))
          .write(
        TenantsCompanion(
          logoObjectKey: Value<String?>(target.path),
          logoContentHash: Value<String?>(hash),
          updatedAt: Value<DateTime>(DateTime.now().toUtc()),
        ),
      );
      await refresh();
      return null;
    } on Exception catch (e) {
      return 'فشل معالجة الشعار: $e';
    }
  }

  Future<String?> savePricingType({
    String? existingId,
    required String name,
    required int hourlyRatePiasters,
    required String category,
  }) async {
    final StaffSession? session = _staff;
    if (session == null || !session.isAdmin) {
      return 'تعديل تسعير الأجهزة متاح للمدير فقط.';
    }
    final String clean = name.trim();
    if (clean.isEmpty) return 'أدخل اسم الفئة / نوع الجهاز.';
    if (hourlyRatePiasters < 0) return 'سعر الساعة غير صالح.';
    final DateTime nowUtc = DateTime.now().toUtc();
    if (existingId == null) {
      await _db.operationsDao.insertPricingType(
        DevicePricingTypesCompanion.insert(
          id: _uuid.v4(),
          tenantId: session.tenantId,
          name: clean,
          hourlyRatePiasters: Value<int>(hourlyRatePiasters),
          category: Value<String>(category),
          sortOrder: Value<int>(state.pricingTypes.length + 1),
          createdAt: Value<DateTime>(nowUtc),
          updatedAt: Value<DateTime>(nowUtc),
        ),
      );
    } else {
      await (_db.update(_db.devicePricingTypes)
            ..where(($DevicePricingTypesTable t) => t.id.equals(existingId)))
          .write(
        DevicePricingTypesCompanion(
          name: Value<String>(clean),
          hourlyRatePiasters: Value<int>(hourlyRatePiasters),
          category: Value<String>(category),
          updatedAt: Value<DateTime>(nowUtc),
        ),
      );
    }
    await refresh();
    await ref.read(gamingRoomsProvider.notifier).refresh();
    return null;
  }

  Future<String?> deletePricingType(String id) async {
    final StaffSession? session = _staff;
    if (session == null || !session.isAdmin) return 'الإجراء متاح للمدير فقط.';
    final DateTime nowUtc = DateTime.now().toUtc();
    await (_db.update(_db.devicePricingTypes)
          ..where(($DevicePricingTypesTable t) => t.id.equals(id)))
        .write(
      DevicePricingTypesCompanion(
        isActive: const Value<bool>(false),
        deletedAt: Value<DateTime>(nowUtc),
        updatedAt: Value<DateTime>(nowUtc),
      ),
    );
    await refresh();
    await ref.read(gamingRoomsProvider.notifier).refresh();
    return null;
  }
}

final NotifierProvider<IdentityPricingController, IdentityPricingState>
identityPricingProvider =
    NotifierProvider<IdentityPricingController, IdentityPricingState>(
      IdentityPricingController.new,
    );
