import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Static security gate: zero secrets, zero empty catches, zero raw print(), zero TODOs', () {
    final List<File> dartFiles = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((File f) => f.path.endsWith('.dart') && !f.path.endsWith('.g.dart'))
        .toList();

    final RegExp secretPattern = RegExp(
      r'(service_role_key|eyJhbGciOi|sk_live_|ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|sb_secret_[A-Za-z0-9_-]{16,}|AKIA[0-9A-Z]{16}|BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY|PORTAL_ADMIN_SECRET\s*=\s*["\x27][^"\x27]+)',
    );
    final RegExp emptyCatch = RegExp(r'catch\s*(\([^)]*\))?\s*\{\s*\}');
    final RegExp rawPrint = RegExp(r'(?<![A-Za-z0-9_])print\(');
    final RegExp todoPattern = RegExp(r'\b(TODO|FIXME|HACK|XXX)\b');
    final RegExp insecureHttp = RegExp(
      r'http://(?!localhost|127\.0\.0\.1|www\.w3\.org)[A-Za-z0-9]',
    );

    for (final File file in dartFiles) {
      final String src = file.readAsStringSync();
      expect(secretPattern.hasMatch(src), isFalse, reason: 'Secret match in ${file.path}');
      expect(emptyCatch.hasMatch(src), isFalse, reason: 'Empty catch in ${file.path}');
      expect(rawPrint.hasMatch(src), isFalse, reason: 'Raw print() in ${file.path}');
      expect(todoPattern.hasMatch(src), isFalse, reason: 'TODO/FIXME in ${file.path}');
      expect(
        insecureHttp.hasMatch(src),
        isFalse,
        reason: 'Insecure http:// URL in ${file.path}',
      );
    }
  });

  test('.gitignore protects keygen_portal, env, keystores, backups, and debug symbols', () {
    final String gi = File('.gitignore').readAsStringSync();
    for (final String needle in const <String>[
      'keygen_portal/',
      '.env',
      'github-token.txt',
      '*.jks',
      '*.keystore',
      'key.properties',
      '*.cbk.gz',
      'debug-info/',
      'Output/',
    ]) {
      expect(gi, contains(needle), reason: 'Missing .gitignore rule: $needle');
    }
  });

  test('CI workflows and Inno Setup preserve AppData and enforce least privilege', () {
    final String iss = File('scripts/classico_pro.iss').readAsStringSync();
    expect(iss, contains('CloseApplications=yes'));
    expect(iss, contains('RestartApplications=yes'));
    expect(iss, contains('{localappdata}'));
    expect(iss, isNot(contains('PrivilegesRequiredOverridesAllowed')));

    final String ps1 = File('scripts/build_all.ps1').readAsStringSync();
    expect(ps1, contains(r'UTF8Encoding]::new($false)'));
    expect(ps1, isNot(contains(r'Set-Content -Path $ManifestPath -Encoding UTF8')));

    final String releaseYml = File('.github/workflows/release.yml').readAsStringSync();
    expect(releaseYml, contains('contents: read'));
    expect(releaseYml, contains('contents: write'));
    expect(releaseYml, contains('--split-per-abi'));
    expect(releaseYml, contains('--obfuscate'));
    expect(releaseYml, contains('--build-name='));
    expect(releaseYml, contains('--build-number='));
    expect(releaseYml, contains('Scrub temporary signing files'));
    expect(releaseYml, contains('latest.json'));
    expect(releaseYml, contains('windows-debug-symbols'));
    expect(releaseYml, contains('android-debug-symbols'));
    expect(releaseYml, isNot(contains('"min_supported_version": ver')));

    // Verify no leaked secrets across SQL, web, scripts, or workflows.
    final RegExp extSecret = RegExp(
      r'(eyJhbGciOi|sk_live_|ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|sb_secret_[A-Za-z0-9_-]{16,}|AKIA[0-9A-Z]{16}|BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY)',
    );
    for (final String dirPath in const <String>[
      'supabase/functions',
      'public_tournament_web/src',
      'scripts',
      '.github/workflows',
    ]) {
      final Directory d = Directory(dirPath);
      if (!d.existsSync()) continue;
      for (final File f in d.listSync(recursive: true).whereType<File>()) {
        expect(extSecret.hasMatch(f.readAsStringSync()), isFalse, reason: 'Secret in ${f.path}');
      }
    }

    final String webYml = File(
      '.github/workflows/deploy-tournament-web.yml',
    ).readAsStringSync();
    expect(webYml, contains('pages: write'));
    expect(webYml, contains('public_tournament_web'));

    final String keepYml = File(
      '.github/workflows/supabase-keepalive.yml',
    ).readAsStringSync();
    expect(keepYml, contains("cron: '0 6 */3 * *'"));
    expect(keepYml, contains('contents: read'));
  });

  test('pubspec.yaml has zero banned packages and no unused data_table_2', () {
    final String pubspec = File('pubspec.yaml').readAsStringSync();
    final RegExp pubKey = RegExp(r'^\s*(sqflite|srag_printer|unified_esc_pos_printer|riverpod_generator|go_router_builder|fluent_ui|get|bloc|lottie|font_awesome|ionicons|data_table_2)\s*:', multiLine: true);
    expect(pubKey.hasMatch(pubspec), isFalse, reason: 'Banned/unused dep found in pubspec.yaml');
  });
}
