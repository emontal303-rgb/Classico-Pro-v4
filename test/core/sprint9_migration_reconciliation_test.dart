import 'dart:convert';
import 'dart:io';

import 'package:classico_pro/core/security/auth_lock_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Sprint 9 — Migration, Security & Reconciliation Guards', () {
    test('Node PBKDF2 hash format verifies identically in Dart SecretHasher', () async {
      // Exact format produced by scripts/lib/migration_utils.mjs hashPasswordPbkdf2()
      const String dummyPassword = 'Test-Migration-Pass-2026!';
      final ProcessResult res = await Process.run('node', <String>[
        '-e',
        '''
import('./scripts/lib/migration_utils.mjs').then(m => {
  console.log(m.hashPasswordPbkdf2(${jsonEncode(dummyPassword)}, { iterations: 120000 }));
});
''',
      ]);
      expect(res.exitCode, 0, reason: '${res.stderr}');
      final String encoded = res.stdout.toString().trim();
      expect(encoded.startsWith(r'pbkdf2_sha256$120000$'), isTrue);
      expect(await SecretHasher.verifySecret(dummyPassword, encoded), isTrue);
      expect(await SecretHasher.verifySecret('WrongPassword', encoded), isFalse);
    });

    test('deploy_clean_supabase.ps1 & migration_utils.mjs block forbidden refs', () {
      final String deployPs1 =
          File('scripts/deploy_clean_supabase.ps1').readAsStringSync();
      final String utilsMjs =
          File('scripts/lib/migration_utils.mjs').readAsStringSync();
      for (final String forbidden in <String>[
        'tzhxoutkaaeluewrazri', // CountMarble
        'qhlxmdbvvqelgbyzpugt', // Legacy Classico v3
      ]) {
        expect(deployPs1, contains(forbidden));
        expect(utilsMjs, contains(forbidden));
      }
      final String gitignore = File('.gitignore').readAsStringSync();
      expect(gitignore, contains('migration_exports/'));
      expect(gitignore, contains('keygen_portal/'));
    });

    test('deploy_clean_supabase.ps1 refuses CountMarble and Legacy in DryRun', () async {
      final String shell = Platform.isWindows ? 'powershell' : 'pwsh';
      for (final String ref in <String>[
        'tzhxoutkaaeluewrazri',
        'qhlxmdbvvqelgbyzpugt',
      ]) {
        final ProcessResult res = await Process.run(shell, <String>[
          '-NoProfile',
          '-ExecutionPolicy',
          'Bypass',
          '-File',
          'scripts/deploy_clean_supabase.ps1',
          '-ProjectRef',
          ref,
          '-DryRun',
        ]);
        expect(res.exitCode, isNot(0));
        expect('${res.stdout}${res.stderr}', contains('ISOLATION_GUARD_BLOCKED'));
      }
    });

    test('migration scripts parse cleanly and enforce exact decimal BigInt math', () async {
      final ProcessResult res = await Process.run('node', <String>[
        '-e',
        '''
import('./scripts/lib/migration_utils.mjs').then(m => {
  const cases = [
    ['0.1', 10n],
    ['19.99', 1999n],
    ['1705', 170500n],
    ['١٬٢٣٤٫٥٠'.replace(/٬/g, ','), 123450n],
    [12.345, 1235n],
    [-40.25, -4025n],
  ];
  for (const [input, expected] of cases) {
    const got = m.egpToPiasters(input);
    if (got !== expected) throw new Error(input + ' -> ' + got + ' != ' + expected);
  }
  const u1 = m.detUuid('t1', 'k1');
  const u2 = m.detUuid('t1', 'k1');
  if (u1 !== u2) throw new Error('detUuid not deterministic');
  console.log('MATH_OK');
});
''',
      ]);
      expect(res.exitCode, 0, reason: '${res.stderr}');
      expect(res.stdout.toString().trim(), 'MATH_OK');
    });
  });
}
