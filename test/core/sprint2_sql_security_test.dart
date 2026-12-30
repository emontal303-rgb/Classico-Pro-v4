import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Supabase migrations satisfy strict Sprint 2 security & greenfield schema invariants', () {
    final Directory migDir = Directory('supabase/migrations');
    expect(migDir.existsSync(), isTrue);

    final List<File> sqlFiles = migDir
        .listSync()
        .whereType<File>()
        .where((File f) => f.path.endsWith('.sql'))
        .toList()
      ..sort((File a, File b) => a.path.compareTo(b.path));
    expect(sqlFiles.length, greaterThanOrEqualTo(4));

    final String allSql = sqlFiles.map((File f) => f.readAsStringSync()).join('\n');
    final String lower = allSql.toLowerCase();
    final String codeOnly = allSql
        .split('\n')
        .where((String l) => !l.trimLeft().startsWith('--'))
        .join('\n');
    final String codeLower = codeOnly.toLowerCase();

    // 1. Forbidden patterns
    expect(
      RegExp(r'using\s*\(\s*true\s*\)', caseSensitive: false).hasMatch(codeOnly),
      isFalse,
      reason: 'Zero USING (TRUE) policies allowed!',
    );
    expect(
      RegExp(r'with\s+check\s*\(\s*true\s*\)', caseSensitive: false).hasMatch(codeOnly),
      isFalse,
      reason: 'Zero WITH CHECK (TRUE) policies allowed!',
    );
    expect(codeLower, isNot(contains('x-machine-id')));
    expect(codeLower, isNot(contains('auth.role()')));
    expect(codeLower, isNot(contains('user_metadata')));
    expect(
      RegExp(r'\bpublic\.cp_[a-z0-9_]+').hasMatch(codeLower),
      isFalse,
      reason: 'No cp_ prefix allowed anywhere in greenfield schema!',
    );

    // 2. All 30 required MASTER_PLAN §9 tables exist + ENABLE ROW LEVEL SECURITY
    const List<String> requiredTables = <String>[
      'tenants',
      'branches',
      'tenant_devices',
      'users',
      'device_pricing_types',
      'gaming_devices',
      'sessions',
      'raw_ingredients',
      'menu_items',
      'recipes',
      'recipe_items',
      'stock_movements',
      'lounge_invoices',
      'customers',
      'customer_ledger',
      'ledger_accounts',
      'journal_entries',
      'journal_lines',
      'daily_financial_summaries',
      'expenses',
      'salary_records',
      'tournaments',
      'tournament_players',
      'tournament_matches',
      'tournament_payments',
      'license_controls',
      'linked_device_grants',
      'device_link_requests',
      'processed_mutations',
      'audit_logs',
    ];

    for (final String table in requiredTables) {
      expect(
        RegExp('create\\s+table\\s+public\\.$table\\b', caseSensitive: false)
            .hasMatch(codeOnly),
        isTrue,
        reason: 'Missing table public.$table',
      );
      expect(
        RegExp(
          'alter\\s+table\\s+public\\.$table\\s+enable\\s+row\\s+level\\s+security',
          caseSensitive: false,
        ).hasMatch(codeOnly),
        isTrue,
        reason: 'RLS not enabled on public.$table',
      );
    }

    // 3. Every SECURITY DEFINER function pins SET search_path
    final List<String> fnBlocks = codeLower.split('create or replace function');
    for (int i = 1; i < fnBlocks.length; i++) {
      final String block = fnBlocks[i];
      if (block.contains('security definer')) {
        expect(
          block.contains('set search_path ='),
          isTrue,
          reason: 'SECURITY DEFINER function #$i missing pinned search_path',
        );
      }
    }

    // 4. Private Realtime & isolated Storage checks
    expect(lower, contains('realtime.messages'));
    expect(lower, contains('realtime.topic()'));
    expect(lower, contains("storage.foldername(name))[1] = 'tenants'"));
    expect(lower, contains('trg_audit_logs_immutable'));
    expect(lower, contains('trg_verify_journal_balanced'));
    expect(lower, contains('trg_guard_linked_device_master'));
    expect(lower, contains('trg_guard_tenant_not_linked'));
    expect(lower, contains('get_public_tournament'));
    expect(lower, contains('bound_public_key = null'));
    expect(lower, contains('revoke update, delete on public.processed_mutations'));
    // Hardened Sprint 2 audit-remediation invariants:
    expect(lower, contains('serial_is_linked'));
    expect(lower, contains('unique nulls not distinct'));
    expect(lower, contains('uq_sessions_one_running_per_device'));
    expect(lower, contains('uq_journal_reversal_once'));
    expect(lower, contains('uq_customer_ledger_reversal_once'));
    expect(lower, contains('trg_tournament_payments_immutable'));
    expect(lower, contains('trg_processed_mutations_immutable'));
    expect(lower, contains('for update'));
    expect(lower, contains('revoke select on public.users'));
    expect(lower, contains('grant update ('));
    expect(lower, contains('tenant_id = excluded.tenant_id'));
    expect(lower, contains('master_serial = excluded.master_serial'));
    expect(lower, contains('branch_id = excluded.branch_id'));
    expect(lower, contains('server_now_utc'));
    expect(lower, contains('rpc_server_now'));
  });

  test('Edge Functions verify Ed25519 proofs and stay under 400 lines', () {
    final Directory fnDir = Directory('supabase/functions');
    expect(fnDir.existsSync(), isTrue);
    final List<File> tsFiles = fnDir
        .listSync(recursive: true)
        .whereType<File>()
        .where((File f) => f.path.endsWith('.ts'))
        .toList();
    expect(tsFiles.length, greaterThanOrEqualTo(5));

    for (final File file in tsFiles) {
      final String content = file.readAsStringSync();
      final int lines = content.split('\n').length;
      expect(lines, lessThanOrEqualTo(400), reason: '${file.path} has $lines lines');
      expect(content, isNot(contains('private_seed_hex')), reason: file.path);
    }

    final String exchange = File(
      'supabase/functions/device-exchange-token/index.ts',
    ).readAsStringSync();
    expect(exchange, contains('exchange_master|'));
    expect(exchange, contains('verifyDeviceProof'));
    expect(exchange, contains('handleLinkHandshakeAction'));
    expect(exchange, contains('server_now_utc'));
    expect(exchange, contains('effective_expires_at'));

    final String portalAdmin = File(
      'supabase/functions/portal-admin/index.ts',
    ).readAsStringSync();
    expect(portalAdmin, contains('DEVICE_ALREADY_LINKED_TO_OTHER_TENANT'));
    expect(portalAdmin, contains('timingSafeEqual'));
    expect(portalAdmin, contains('defaultPermissionsForRole'));

    final String sharedCrypto = File(
      'supabase/functions/_shared/crypto.ts',
    ).readAsStringSync();
    expect(sharedCrypto, contains('parseStrictExpiryUtc'));
    expect(sharedCrypto, contains('computeRemainingDays'));

    // Verify optional gitignored local portal HTML never embeds private seeds.
    final File portalHtml = File('keygen_portal/ClassicoPro_Keygen_Local.html');
    if (portalHtml.existsSync()) {
      final String html = portalHtml.readAsStringSync();
      expect(html, isNot(contains('private_seed_hex')));
      expect(html, isNot(contains('service_role')));
      expect(html, contains('parseStrictEodUtc'));
      expect(html, contains('remainingDays'));
    }
  });

  test('Client Dart code contains zero secrets, zero service_role, and zero banned patterns', () {
    final Directory libDir = Directory('lib');
    final List<File> dartFiles = libDir
        .listSync(recursive: true)
        .whereType<File>()
        .where((File f) => f.path.endsWith('.dart'))
        .toList();

    for (final File file in dartFiles) {
      final String raw = file.readAsStringSync();
      final String code = raw
          .split('\n')
          .map((String l) => l.replaceFirst(RegExp(r'//.*$'), ''))
          .join('\n');
      expect(code, isNot(contains('service_role')), reason: file.path);
      expect(code, isNot(contains('SUPABASE_SERVICE_ROLE_KEY')), reason: file.path);
      expect(code, isNot(contains('PORTAL_ADMIN_SECRET')), reason: file.path);
      expect(code, isNot(contains('private_seed_hex')), reason: file.path);
      expect(code, isNot(contains('x-machine-id')), reason: file.path);
      expect(code, isNot(contains('StateNotifier')), reason: file.path);
      expect(
        RegExp(r'https://[a-z0-9]{12,}\.supabase\.co', caseSensitive: false)
            .hasMatch(code),
        isFalse,
        reason: 'Hardcoded Supabase project URL in ${file.path}',
      );
      expect(
        RegExp(r'catch\s*\([^)]*\)\s*\{\s*\}').hasMatch(code),
        isFalse,
        reason: 'Empty catch block in ${file.path}',
      );
    }
  });
}
