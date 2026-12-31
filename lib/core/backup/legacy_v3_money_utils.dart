import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// Exact decimal, deterministic UUID, category normalization & Base64 logo
/// extraction helpers for importing legacy Classico V3 `database.json` files.
abstract final class LegacyV3MoneyUtils {
  /// Parses legacy decimal EGP (supports Arabic-Indic digits & `٫`) into
  /// exact integer piasters using half-up rounding (zero float drift!).
  static int egpToPiasters(Object? raw) {
    if (raw == null || raw is bool) return 0;
    String s;
    if (raw is int) return raw * 100;
    if (raw is num) {
      if (!raw.isFinite) return 0;
      s = raw.toStringAsFixed(8).replaceFirst(RegExp(r'\.?0+$'), '');
    } else {
      s = raw
          .toString()
          .trim()
          .replaceAllMapped(
            RegExp(r'[٠-٩]'),
            (Match m) => String.fromCharCode(m.group(0)!.codeUnitAt(0) - 0x0660 + 48),
          )
          .replaceAll('٫', '.')
          .replaceAll(',', '');
    }
    if (s.isEmpty || s == '-' || s == '+') return 0;
    final bool neg = s.startsWith('-');
    final String unsigned =
        (neg || s.startsWith('+')) ? s.substring(1) : s;
    final List<String> parts = unsigned.split('.');
    if (parts.length > 2 ||
        !RegExp(r'^\d*$').hasMatch(parts[0]) ||
        (parts.length == 2 && !RegExp(r'^\d*$').hasMatch(parts[1]))) {
      throw FormatException('قيمة مالية غير صالحة في ملف الاستيراد: $raw');
    }
    final BigInt whole = BigInt.parse(parts[0].isEmpty ? '0' : parts[0]);
    final String fracRaw = parts.length == 2 ? parts[1] : '';
    final String fracPadded = '${fracRaw}000'.substring(0, 3);
    BigInt piasters = whole * BigInt.from(100) +
        BigInt.parse(fracPadded.substring(0, 2));
    if (int.parse(fracPadded[2]) >= 5) {
      piasters += BigInt.one;
    }
    final BigInt signed = neg ? -piasters : piasters;
    return signed.toInt();
  }

  /// Deterministic RFC-4122-shaped UUID derived from SHA-256(namespace|key).
  static String detUuid(String namespace, String key) {
    final List<int> digest = sha256
        .convert(utf8.encode('classico-pro-v4-mig|$namespace|$key'))
        .bytes;
    final Uint8List b = Uint8List.fromList(digest.sublist(0, 16));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final String hex = b
        .map((int v) => v.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20, 32)}';
  }

  static String normalizeIsoUtc(Object? raw, String fallbackIso) {
    if (raw == null) return fallbackIso;
    if (raw is num && raw.isFinite) {
      return DateTime.fromMillisecondsSinceEpoch(
        raw.toInt(),
        isUtc: true,
      ).toIso8601String();
    }
    final String s = raw.toString().trim();
    if (s.isEmpty) return fallbackIso;
    final DateTime? parsed = DateTime.tryParse(s);
    return parsed?.toUtc().toIso8601String() ?? fallbackIso;
  }

  static String formatPiasters(int piasters) {
    final bool neg = piasters < 0;
    final int abs = piasters.abs();
    return '${neg ? '-' : ''}${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
  }

  static String normalizeExpenseCategory(Object? raw) {
    final String s = (raw ?? '').toString().trim().toLowerCase();
    return switch (s) {
      'بضاعة' || 'goods' => 'goods',
      'كهرباء' || 'electricity' => 'electricity',
      'غاز' || 'gas' => 'gas',
      'مياه' || 'water' => 'water',
      'إيجار' || 'ايجار' || 'rent' => 'rent',
      'قطع غيار' || 'spare_parts' => 'spare_parts',
      'صيانة' || 'maintenance' => 'maintenance',
      'نثرية' || 'petty' => 'petty',
      _ => 'other',
    };
  }

  static String normalizeDeviceCategory(String name) {
    final String s = name.toLowerCase();
    if (s.contains('بلياردو') || s.contains('billiard') || s.contains('pool')) {
      return 'billiard';
    }
    if (s.contains('تنس') ||
        s.contains('بينج') ||
        s.contains('ping') ||
        s.contains('pong')) {
      return 'ping_pong';
    }
    if (s.contains('ps') ||
        s.contains('بلاي') ||
        s.contains('play') ||
        s.contains('جهاز')) {
      return 'playstation';
    }
    return 'other';
  }

  static String normalizeMenuCategoryKey(String name) {
    final String s = name.toLowerCase();
    if (s.contains('وافل') || s.contains('waffle')) return 'waffle';
    if (s.contains('بان كيك') || s.contains('pancake')) return 'pancake';
    if (s.contains('ساندوتش') || s.contains('كريب') || s.contains('برجر')) {
      return 'sandwich';
    }
    if (s.contains('موهيتو') || s.contains('mojito')) return 'mojito';
    if (s.contains('بيبسي') || s.contains('كانز') || s.contains('كولا')) {
      return 'soda';
    }
    if (s.contains('اندومي') || s.contains('نودلز')) return 'noodles';
    if (s.contains('ميلك') || s.contains('لبن')) return 'milkshake';
    if (s.contains('ايس') || s.contains('آيس') || s.contains('سموذي')) {
      return 'smoothie';
    }
    if (s.contains('عصير') || s.contains('juice')) return 'juice';
    if (s.contains('قهوة') ||
        s.contains('نسكافيه') ||
        s.contains('كابتشينو') ||
        s.contains('لاتيه')) {
      return 'coffee';
    }
    if (s.contains('شاي') || s.contains('ينسون') || s.contains('نعناع')) {
      return 'tea';
    }
    if (s.contains('مياه') || s.contains('ماء')) return 'water';
    if (s.contains('شيشة') || s.contains('معسل') || s.contains('فحم')) {
      return 'shisha';
    }
    return 'other';
  }

  /// Decodes a Base64 logo data URL detecting real MIME via magic bytes.
  /// Saves strictly outside SQLite (zero Base64 inside database tables!).
  static Future<({String fileName, String objectKey, String hash})?>
      extractLogoAsset({
    required Object? dataUrl,
    required String tenantId,
    Directory? outDir,
  }) async {
    if (dataUrl is! String || !dataUrl.startsWith('data:')) return null;
    final int comma = dataUrl.indexOf(',');
    if (comma < 0) return null;
    final String b64 = dataUrl.substring(comma + 1).trim();
    if (b64.isEmpty) return null;
    final Uint8List bytes;
    try {
      bytes = base64Decode(b64);
    } on FormatException {
      return null;
    }
    if (bytes.isEmpty) return null;

    String ext = 'png';
    if (bytes.length >= 3 &&
        bytes[0] == 0xff &&
        bytes[1] == 0xd8 &&
        bytes[2] == 0xff) {
      ext = 'jpg';
    } else if (bytes.length >= 12 &&
        String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
        String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
      ext = 'webp';
    }
    final String hash = sha256.convert(bytes).toString();
    final String fileName = 'brand_logo.$ext';
    final String objectKey = 'tenants/$tenantId/$fileName';
    if (outDir != null) {
      if (!outDir.existsSync()) await outDir.create(recursive: true);
      final File f = File(p.join(outDir.path, fileName));
      await f.writeAsBytes(bytes, flush: true);
    }
    return (fileName: fileName, objectKey: objectKey, hash: hash);
  }

  /// Converts legacy `permissions` map to Classico Pro v4 RBAC module map,
  /// preserving explicit per-module `full`/`view` grants for non-admin staff.
  static Map<String, AccessLevel> convertLegacyPermissions(Object? rawPerms) {
    final Map<String, AccessLevel> result = <String, AccessLevel>{
      for (final RbacModuleDef m in RbacCatalog.modules) m.key: AccessLevel.hidden,
    };
    if (rawPerms is! Map<Object?, Object?>) {
      return RbacCatalog.cashierPreset();
    }
    bool anyMapped = false;
    for (final RbacModuleDef m in RbacCatalog.modules) {
      if (!rawPerms.containsKey(m.key)) continue;
      final Object? v = rawPerms[m.key];
      if (v == true || v == 'full' || v == 'edit') {
        result[m.key] = AccessLevel.full;
        anyMapped = true;
      } else if (v == 'view' || v == 'read') {
        result[m.key] = AccessLevel.view;
        anyMapped = true;
      }
    }
    return anyMapped ? result : RbacCatalog.cashierPreset();
  }
}
