import 'dart:convert';
import 'dart:io';

import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/accounting/room_pricing_calculator.dart';
import 'package:classico_pro/core/backup/legacy_v3_models.dart';
import 'package:classico_pro/core/backup/legacy_v3_money_utils.dart';
import 'package:classico_pro/core/backup/legacy_v3_transform_customers.dart';
import 'package:classico_pro/core/backup/legacy_v3_transform_lounge.dart';
import 'package:classico_pro/core/backup/legacy_v3_transform_sessions.dart';
import 'package:classico_pro/core/backup/legacy_v3_transform_vouchers.dart';
import 'package:classico_pro/core/security/auth_lock_controller.dart';
import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:uuid/uuid.dart';

export 'package:classico_pro/core/backup/legacy_v3_models.dart'
    show LegacyV3ImportReport;

/// Converts a legacy Classico V3 `database.json` Map into exact Drift SQLite
/// row maps with PBKDF2 passwords, zero Base64 blobs, balanced double-entry
/// journals (`SUM == 0`), and `0.00 EGP` reconciliation check.
abstract final class LegacyV3Transform {
  static bool looksLikeLegacyV3Json(Map<String, Object?> map) =>
      map.containsKey('classico_devices') ||
      map.containsKey('classico_menu') ||
      map.containsKey('classico_customers') ||
      map.containsKey('classico_history');

  static Future<
      ({
        Map<String, List<Map<String, Object?>>> tables,
        LegacyV3ImportReport report,
      })> transform({
    required Map<String, Object?> legacy,
    required String targetSerial,
    Directory? brandingOutDir,
    DateTime? nowUtc,
    int pbkdf2Iterations = SecretHasher.defaultIterations,
  }) async {
    final String nowIso = (nowUtc ?? DateTime.now()).toUtc().toIso8601String();
    final String cleanSerial =
        targetSerial.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    final String tenantId = LegacyV3MoneyUtils.detUuid('tenant', cleanSerial);
    final String branchId = LegacyV3MoneyUtils.detUuid(tenantId, 'branch:MAIN');
    final List<String> warnings = <String>[];

    final Map<String, Object?> settings =
        legacy['classico_app_settings'] is Map<String, Object?>
            ? legacy['classico_app_settings']! as Map<String, Object?>
            : const <String, Object?>{};
    final String rawName = (settings['appName'] ?? '').toString().trim();
    final String businessName = rawName.isNotEmpty ? rawName : 'Classico Pro';

    final ({String fileName, String objectKey, String hash})? logo =
        await LegacyV3MoneyUtils.extractLogoAsset(
          dataUrl: settings['appLogo'],
          tenantId: tenantId,
          outDir: brandingOutDir,
        );

    final List<Map<String, Object?>> tenants = <Map<String, Object?>>[
      <String, Object?>{
        'id': tenantId, 'business_name': businessName,
        'master_device_serial':
            cleanSerial.isEmpty ? 'LOCAL-$tenantId' : cleanSerial,
        'logo_object_key': logo?.objectKey, 'logo_content_hash': logo?.hash,
        'license_status': 'active', 'max_devices': 10,
        'multi_branch_enabled': 0,
        'page_visibility_json': jsonEncode(
          settings['pageVisibility'] is List
              ? settings['pageVisibility']
              : const <String>[],
        ),
        'settings_json': jsonEncode(<String, Object?>{
          'last_journal_closure_utc': legacy['classico_last_journal_closure'],
          'migrated_from_v3_at': nowIso,
        }),
        'legacy_machine_id': null, 'created_at': nowIso,
        'updated_at': nowIso, 'deleted_at': null,
      },
    ];
    final List<Map<String, Object?>> branches = <Map<String, Object?>>[
      <String, Object?>{
        'id': branchId, 'tenant_id': tenantId, 'name': 'الفرع الرئيسي',
        'code': 'MAIN', 'address': null, 'phone': null, 'is_main': 1,
        'is_active': 1, 'created_at': nowIso,
        'updated_at': nowIso, 'deleted_at': null,
      },
    ];

    final ({
      List<Map<String, Object?>> users,
      Map<String, String> idByKey,
      String adminId,
    }) userPack = await _buildUsers(
      legacy: legacy,
      tenantId: tenantId,
      branchId: branchId,
      nowIso: nowIso,
      iterations: pbkdf2Iterations,
      warnings: warnings,
    );
    String resolveUser(Object? raw) =>
        userPack.idByKey[(raw ?? '').toString().trim().toLowerCase()] ??
        userPack.adminId;

    final Map<String, String> acctIds = <String, String>{};
    final List<Map<String, Object?>> ledgerAccounts = LedgerAccountCodes
        .defaults
        .map((DefaultAccountDef d) {
          final String id =
              LegacyV3MoneyUtils.detUuid(tenantId, 'acct:${d.code}');
          acctIds[d.code] = id;
          return <String, Object?>{
            'id': id, 'tenant_id': tenantId, 'code': d.code, 'name': d.name,
            'account_type': d.accountType, 'is_system': 1,
            'created_at': nowIso, 'updated_at': nowIso, 'deleted_at': null,
          };
        })
        .toList(growable: false);

    final List<Map<String, Object?>> pricingTypes = RoomPricingCalculator
        .defaultPricingTypes
        .map((DefaultPricingTypeDef pt) => <String, Object?>{
              'id': LegacyV3MoneyUtils.detUuid(tenantId, 'pricing:${pt.name}'),
              'tenant_id': tenantId, 'name': pt.name,
              'hourly_rate_piasters': pt.hourlyRatePiasters,
              'category': pt.category, 'sort_order': pt.sortOrder,
              'is_active': 1, 'created_at': nowIso,
              'updated_at': nowIso, 'deleted_at': null,
            })
        .toList(growable: false);

    final Map<String, String> menuIds = <String, String>{};
    final List<Map<String, Object?>> menuItems = <Map<String, Object?>>[];
    final List<Object?> menuRaw = legacy['classico_menu'] is List<Object?>
        ? legacy['classico_menu']! as List<Object?>
        : const <Object?>[];
    for (int i = 0; i < menuRaw.length; i++) {
      final Object? raw = menuRaw[i];
      if (raw is! Map<String, Object?>) continue;
      final String legId = (raw['id'] ?? 'menu_$i').toString();
      final String id = LegacyV3MoneyUtils.detUuid(tenantId, 'menu:$legId');
      menuIds[legId] = id;
      final String name = (raw['name'] ?? 'صنف').toString().trim();
      menuItems.add(<String, Object?>{
        'id': id, 'tenant_id': tenantId, 'name': name,
        'category_key': LegacyV3MoneyUtils.normalizeMenuCategoryKey(name),
        'sale_price_piasters': LegacyV3MoneyUtils.egpToPiasters(raw['price']),
        'is_direct_stock': 0, 'direct_ingredient_id': null, 'is_active': 1,
        'legacy_id': legId, 'created_at': nowIso,
        'updated_at': nowIso, 'deleted_at': null,
      });
    }

    final List<Map<String, Object?>> je = <Map<String, Object?>>[];
    final List<Map<String, Object?>> jl = <Map<String, Object?>>[];
    final Map<String, List<Map<String, Object?>>> sess =
        LegacyV3SessionsTransform.build(
          legacy: legacy, tenantId: tenantId, branchId: branchId,
          menuIdByLegacy: menuIds, defaultAdminUserId: userPack.adminId,
          resolveUserId: resolveUser, nowIso: nowIso, warnings: warnings,
          journalEntries: je, journalLines: jl,
          accountIdForCode: (String c) => acctIds[c]!,
        );
    final Map<String, List<Map<String, Object?>>> lounge =
        LegacyV3LoungeTransform.build(
          legacy: legacy, tenantId: tenantId, branchId: branchId,
          menuIdByLegacy: menuIds, defaultAdminUserId: userPack.adminId,
          resolveUserId: resolveUser, nowIso: nowIso,
          journalEntries: je, journalLines: jl,
          accountIdForCode: (String c) => acctIds[c]!,
        );
    final Map<String, Object?> cust = LegacyV3CustomersTransform.build(
      legacy: legacy, tenantId: tenantId, branchId: branchId,
      resolveUserId: resolveUser, nowIso: nowIso, warnings: warnings,
      journalEntries: je, journalLines: jl,
      accountIdForCode: (String c) => acctIds[c]!,
    );
    final Map<String, Object?> vouchers = LegacyV3VoucherTransform.buildVouchers(
      legacy: legacy, tenantId: tenantId, branchId: branchId,
      resolveUserId: resolveUser, resolveEmployeeUserId: resolveUser,
      nowIso: nowIso, warnings: warnings, journalEntries: je, journalLines: jl,
      accountIdForCode: (String c) => acctIds[c]!,
    );

    final Map<String, int> sumByJe = <String, int>{};
    for (final Map<String, Object?> line in jl) {
      final String id = line['journal_entry_id']! as String;
      sumByJe[id] = (sumByJe[id] ?? 0) + (line['amount_piasters']! as int);
    }
    for (final Map<String, Object?> e in je) {
      final int s = sumByJe[e['id']! as String] ?? 0;
      if (s != 0) throw StateError('قيد غير متوازن (${e['id']}): $s');
    }

    final List<Map<String, Object?>> customers =
        cust['customers']! as List<Map<String, Object?>>;
    final List<Map<String, Object?>> expenses =
        vouchers['expenses']! as List<Map<String, Object?>>;
    final List<Map<String, Object?>> salaries =
        vouchers['salary_records']! as List<Map<String, Object?>>;
    final int srcBal = _legacyActiveCustomerNetPiasters(legacy);
    final int v4Bal = customers
        .where((c) => c['is_archived'] == 0)
        .fold<int>(0, (int a, c) => a + (c['balance_piasters']! as int));
    final int diff = v4Bal - srcBal;

    final List<Map<String, Object?>> summaries =
        LegacyV3VoucherTransform.buildDailySummaries(
          tenantId: tenantId, branchId: branchId,
          sessions: sess['sessions']!,
          loungeInvoices: lounge['lounge_invoices']!,
          expenses: expenses, salaryRecords: salaries,
          customerLedger: cust['customer_ledger']! as List<Map<String, Object?>>,
          nowIso: nowIso,
        );

    return (
      tables: <String, List<Map<String, Object?>>>{
        'tenants': tenants, 'branches': branches, 'users': userPack.users,
        'ledger_accounts': ledgerAccounts,
        'device_pricing_types': pricingTypes,
        'gaming_devices': sess['gaming_devices']!,
        'customers': customers, 'menu_items': menuItems,
        'sessions': sess['sessions']!,
        'session_orders': sess['session_orders']!,
        'lounge_invoices': lounge['lounge_invoices']!,
        'lounge_invoice_items': lounge['lounge_invoice_items']!,
        'customer_ledger': cust['customer_ledger']! as List<Map<String, Object?>>,
        'expenses': expenses, 'salary_records': salaries,
        'journal_entries': je, 'journal_lines': jl,
        'daily_financial_summaries': summaries,
        'audit_logs': vouchers['audit_logs']! as List<Map<String, Object?>>,
      },
      report: LegacyV3ImportReport(
        ok: diff == 0,
        devicesCount: sess['gaming_devices']!.where((d) => d['is_active'] == 1).length,
        openSessionsCount: sess['sessions']!.where((s) => s['status'] == 'running').length,
        closedSessionsCount: sess['sessions']!.where((s) => s['status'] == 'closed').length,
        menuCount: menuItems.length,
        loungeOpenCount: lounge['lounge_invoices']!.where((l) => l['status'] == 'open').length,
        loungeClosedCount: lounge['lounge_invoices']!.where((l) => l['status'] == 'closed').length,
        customersCount: customers.where((c) => c['is_archived'] == 0).length,
        customerNetBalancePiasters: v4Bal,
        expensesCount: expenses.length,
        expensesTotalPiasters: expenses.fold<int>(0, (a, e) => a + (e['amount_piasters']! as int)),
        salariesCount: salaries.length,
        salariesTotalPiasters: salaries.fold<int>(0, (a, s) => a + (s['amount_piasters']! as int)),
        usersCount: userPack.users.where((u) => u['is_active'] == 1).length,
        duplicatePaymentsRemoved: cust['dup_payments']! as int,
        duplicateDebtsRemoved: cust['dup_debts']! as int,
        duplicateExpensesRemoved: vouchers['dup_expenses']! as int,
        warnings: warnings,
        discrepancyPiasters: diff,
      ),
    );
  }

  static int _legacyActiveCustomerNetPiasters(Map<String, Object?> legacy) {
    int sum = 0;
    final List<Object?> list = legacy['classico_customers'] is List<Object?>
        ? legacy['classico_customers']! as List<Object?>
        : const <Object?>[];
    for (final Map<String, Object?> c in list.whereType<Map<String, Object?>>()) {
      final List<Object?> led =
          c['ledger'] is List<Object?> ? c['ledger']! as List<Object?> : const <Object?>[];
      for (final Map<String, Object?> e in led.whereType<Map<String, Object?>>()) {
        final int amt = LegacyV3MoneyUtils.egpToPiasters(e['amount']);
        final String t = (e['type'] ?? 'debt').toString().toLowerCase();
        if (t == 'payment' || t == 'pay' || t == 'settlement' || amt < 0) {
          sum -= amt.abs();
        } else {
          sum += amt.abs();
        }
      }
    }
    return sum;
  }

  static Future<({
    List<Map<String, Object?>> users,
    Map<String, String> idByKey,
    String adminId,
  })> _buildUsers({
    required Map<String, Object?> legacy,
    required String tenantId,
    required String branchId,
    required String nowIso,
    required int iterations,
    required List<String> warnings,
  }) async {
    const Uuid uuid = Uuid();
    final List<Map<String, Object?>> users = <Map<String, Object?>>[];
    final Map<String, String> idByKey = <String, String>{};
    String? adminId;
    final Map<String, Object?> rawUsers =
        legacy['classico_users'] is Map<String, Object?>
            ? legacy['classico_users']! as Map<String, Object?>
            : const <String, Object?>{};
    for (final MapEntry<String, Object?> entry in rawUsers.entries) {
      if (entry.value is! Map<String, Object?>) continue;
      final Map<String, Object?> u = entry.value! as Map<String, Object?>;
      final String display = (u['username'] ?? entry.key).toString().trim();
      final String uname = display.toLowerCase();
      final bool isAdmin =
          u['role'] == 'manager' || u['role'] == 'admin' || uname == 'admin';
      final String uid = LegacyV3MoneyUtils.detUuid(tenantId, 'user:$uname');
      if (isAdmin && adminId == null) adminId = uid;
      final String rawPw =
          (u['password'] is String && (u['password']! as String).isNotEmpty)
              ? u['password']! as String
              : uuid.v4();
      final int sal =
          LegacyV3MoneyUtils.egpToPiasters(u['salaryAmount'] ?? u['baseSalary'] ?? 0);
      final String cycle = (u['salaryType'] ?? u['salaryCycle'] ?? 'monthly')
              .toString().toLowerCase().contains('week')
          ? 'weekly'
          : 'monthly';
      users.add(<String, Object?>{
        'id': uid, 'tenant_id': tenantId, 'branch_id': branchId,
        'username': uname, 'display_name': display,
        'password_hash': await SecretHasher.hashSecret(rawPw, iterations: iterations),
        'pin_hash': null, 'role': isAdmin ? 'admin' : 'cashier',
        'base_salary_piasters': sal < 0 ? 0 : sal, 'salary_cycle': cycle,
        'permissions_json': jsonEncode(
          RbacCatalog.toPermissionsPayload(
            isAdmin
                ? RbacCatalog.allFull()
                : LegacyV3MoneyUtils.convertLegacyPermissions(u['permissions']),
          ),
        ),
        'is_active': 1,
        'is_protected_admin': (uname == 'admin' || (isAdmin && adminId == uid)) ? 1 : 0,
        'joined_at': LegacyV3MoneyUtils.normalizeIsoUtc(u['createdAt'] ?? u['joinedAt'], nowIso),
        'legacy_id': (u['id'] ?? entry.key).toString(),
        'created_at': LegacyV3MoneyUtils.normalizeIsoUtc(u['createdAt'] ?? u['joinedAt'], nowIso),
        'updated_at': nowIso, 'deleted_at': null,
      });
      idByKey[entry.key.trim().toLowerCase()] = uid;
      idByKey[uname] = uid;
    }
    if (adminId == null) {
      adminId = LegacyV3MoneyUtils.detUuid(tenantId, 'user:admin_fallback');
      users.insert(0, <String, Object?>{
        'id': adminId, 'tenant_id': tenantId, 'branch_id': branchId,
        'username': 'admin', 'display_name': 'المدير العام',
        'password_hash': await SecretHasher.hashSecret(uuid.v4(), iterations: iterations),
        'pin_hash': null, 'role': 'admin', 'base_salary_piasters': 0,
        'salary_cycle': 'monthly',
        'permissions_json': jsonEncode(RbacCatalog.toPermissionsPayload(RbacCatalog.allFull())),
        'is_active': 1, 'is_protected_admin': 1, 'joined_at': nowIso,
        'legacy_id': 'admin_fallback', 'created_at': nowIso, 'updated_at': nowIso,
        'deleted_at': null,
      });
      idByKey['admin'] = adminId;
      warnings.add('لم يوجد حساب مدير؛ تم إنشاء حساب admin احتياطي.');
    }
    // Synthesize archived users for deleted legacy salary employees
    final List<Object?> salRaw = legacy['classico_archived_salaries'] is List<Object?>
        ? legacy['classico_archived_salaries']! as List<Object?>
        : const <Object?>[];
    for (final Map<String, Object?> s in salRaw.whereType<Map<String, Object?>>()) {
      final String key = (s['username'] ?? '').toString().trim().toLowerCase();
      if (key.isEmpty || idByKey.containsKey(key)) continue;
      final String sid = LegacyV3MoneyUtils.detUuid(tenantId, 'user_archived:$key');
      users.add(<String, Object?>{
        'id': sid, 'tenant_id': tenantId, 'branch_id': branchId,
        'username': 'archived_${sid.substring(0, 8)}',
        'display_name': s['username'].toString().trim(),
        'password_hash': await SecretHasher.hashSecret(uuid.v4(), iterations: iterations),
        'pin_hash': null, 'role': 'cashier', 'base_salary_piasters': 0,
        'salary_cycle': 'monthly',
        'permissions_json': jsonEncode(RbacCatalog.toPermissionsPayload(RbacCatalog.allHidden())),
        'is_active': 0, 'is_protected_admin': 0, 'joined_at': nowIso,
        'legacy_id': 'archived:${s['username'].toString().trim()}',
        'created_at': nowIso, 'updated_at': nowIso, 'deleted_at': nowIso,
      });
      idByKey[key] = sid;
    }
    return (users: users, idByKey: idByKey, adminId: adminId);
  }
}
