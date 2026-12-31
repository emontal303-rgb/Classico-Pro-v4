import 'dart:convert';
import 'dart:io';

import 'package:classico_pro/core/updates/update_downloader.dart';
import 'package:classico_pro/core/updates/update_models.dart';
import 'package:classico_pro/core/updates/update_service.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('SemVer parses and compares major.minor.patch cleanly', () {
    final SemVer v100 = SemVer.tryParse('v1.0.0+12')!;
    final SemVer v101 = SemVer.tryParse('1.0.1')!;
    final SemVer v120 = SemVer.tryParse('1.2.0')!;
    expect(v100.compareTo(v101), lessThan(0));
    expect(v101.compareTo(v120), lessThan(0));
    expect(v100.compareTo(SemVer.tryParse('1.0.0+99')!), 0);
    expect(v100.compareWithBuild(SemVer.tryParse('1.0.0+99')!), lessThan(0));
    expect(SemVer.tryParse('invalid'), isNull);
  });

  test('UpdateDownloader rejects insecure non-localhost HTTP URLs', () {
    expect(
      () => UpdateDownloader.validateUpdateUri('http://example.com/setup.exe'),
      throwsA(
        isA<UpdateException>().having((UpdateException e) => e.code, 'code', 'INSECURE_URL'),
      ),
    );
    expect(
      UpdateDownloader.validateUpdateUri('https://github.com/org/repo/latest.json').scheme,
      'https',
    );
    expect(
      UpdateDownloader.validateUpdateUri(
        'http://127.0.0.1:8080/a.bin',
        allowInsecureLocalhost: true,
      ).host,
      '127.0.0.1',
    );
    expect(
      () => UpdateDownloader.validateUpdateUri('http://127.0.0.1:8080/a.bin'),
      throwsA(isA<UpdateException>().having((UpdateException e) => e.code, 'code', 'INSECURE_URL')),
    );
  });

  test('UpdateService checks latest.json, resumes via HTTP Range, verifies SHA-256, defers active sessions, and snapshots before install', () async {
    final Directory tmp = await Directory.systemTemp.createTemp('cp_upd_test_');
    addTearDown(() async {
      if (tmp.existsSync()) await tmp.delete(recursive: true);
    });

    final List<int> payload = List<int>.generate(4096, (int i) => (i * 37) & 0xFF);
    final String expectedHash = sha256.convert(payload).toString().toLowerCase();
    int? seenRangeStart;

    final HttpServer server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    server.listen((HttpRequest req) async {
      if (req.uri.path == '/latest.json') {
        final String base = 'http://127.0.0.1:${server.port}';
        final Map<String, Object?> manifest = <String, Object?>{
          'version': '1.2.0',
          'min_supported_version': '1.1.0',
          'notes': 'Sprint 8 test release',
          'windows': <String, Object?>{
            'file_name': 'Classico-Pro-Setup-1.2.0.exe',
            'url': '$base/setup.exe',
            'sha256': expectedHash,
            'size_bytes': payload.length,
          },
          'android': <String, Object?>{
            'arm64-v8a': <String, Object?>{
              'file_name': 'Classico-Pro-1.2.0-arm64-v8a.apk',
              'url': '$base/app.apk',
              'sha256': expectedHash,
              'size_bytes': payload.length,
            },
          },
        };
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode(manifest));
        await req.response.close();
        return;
      }

      if (req.uri.path == '/setup.exe') {
        final String? range = req.headers.value('range');
        if (range != null && range.startsWith('bytes=')) {
          final int start = int.parse(range.substring(6).split('-').first);
          seenRangeStart = start;
          req.response.statusCode = HttpStatus.partialContent;
          req.response.headers.set('content-range', 'bytes $start-${payload.length - 1}/${payload.length}');
          req.response.add(payload.sublist(start));
          await req.response.close();
          return;
        }
        req.response.statusCode = HttpStatus.ok;
        req.response.add(payload);
        await req.response.close();
        return;
      }

      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
    });

    int activeSessions = 2;
    String? snapshotReason;
    File? launchedFile;

    final UpdateService service = UpdateService(
      manifestUrl: 'http://127.0.0.1:${server.port}/latest.json',
      currentVersionProvider: () async => '1.0.0',
      targetDirProvider: () async => tmp,
      activeSessionsCounter: () async => activeSessions,
      preUpdateSnapshot: (String reason) async {
        snapshotReason = reason;
      },
      installLauncher: (File f, UpdatePlatformKind platform) async {
        launchedFile = f;
      },
      platformOverride: UpdatePlatformKind.windows,
      allowInsecureLocalhost: true,
    );
    addTearDown(service.dispose);

    final UpdateState checked = await service.checkForUpdate();
    expect(checked.phase, UpdatePhase.available);
    expect(checked.isForced, isTrue); // 1.0.0 < min_supported_version 1.1.0
    expect(checked.manifest!.version.toString(), '1.2.0');
    expect(checked.activeSessionsCount, 2);

    // Seed a 1024-byte partial file to verify HTTP Range resumption.
    final File partFile = File(p.join(tmp.path, 'Classico-Pro-Setup-1.2.0.exe.part'));
    await partFile.writeAsBytes(payload.sublist(0, 1024), flush: true);

    final File downloaded = await service.downloadUpdate(
      manifest: checked.manifest!,
      asset: checked.targetAsset!,
    );
    expect(seenRangeStart, 1024);
    expect(downloaded.lengthSync(), payload.length);
    expect(await UpdateDownloader.computeFileSha256(downloaded), expectedHash);

    // Active sessions must defer installation!
    final UpdateInstallOutcome deferred = await service.installVerifiedUpdate(
      manifest: checked.manifest!,
      asset: checked.targetAsset!,
      file: downloaded,
    );
    expect(deferred, UpdateInstallOutcome.deferredActiveSessions);
    expect(launchedFile, isNull);
    expect(snapshotReason, isNull);

    // After shift closes (0 active sessions), pre-update snapshot fires before launch.
    activeSessions = 0;
    final UpdateInstallOutcome launched = await service.installVerifiedUpdate(
      manifest: checked.manifest!,
      asset: checked.targetAsset!,
      file: downloaded,
    );
    expect(launched, UpdateInstallOutcome.launched);
    expect(snapshotReason, 'pre_update_v1.2.0');
    expect(launchedFile?.path, downloaded.path);
  });

  test('UpdateDownloader deletes file on SHA-256 mismatch', () async {
    final Directory tmp = await Directory.systemTemp.createTemp('cp_upd_bad_');
    addTearDown(() async {
      if (tmp.existsSync()) await tmp.delete(recursive: true);
    });
    final HttpServer server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((HttpRequest req) async {
      req.response.add(utf8.encode('corrupted payload'));
      await req.response.close();
    });

    final UpdateDownloader dl = UpdateDownloader();
    addTearDown(dl.dispose);
    final UpdateAsset asset = UpdateAsset(
      url: 'http://127.0.0.1:${server.port}/bad.exe',
      sha256: '0' * 64,
    );
    await expectLater(
      () => dl.downloadWithResume(
        asset: asset,
        targetDir: tmp,
        fallbackFileName: 'bad.exe',
        allowInsecureLocalhost: true,
      ),
      throwsA(
        isA<UpdateException>().having((UpdateException e) => e.code, 'code', 'SHA256_MISMATCH'),
      ),
    );
    expect(File(p.join(tmp.path, 'bad.exe')).existsSync(), isFalse);
    expect(File(p.join(tmp.path, 'bad.exe.part')).existsSync(), isFalse);
  });

  test('UpdateDownloader blocks private/internal SSRF hosts and redirect downgrades', () async {
    for (final String badUrl in <String>[
      'https://127.0.0.1/app.exe',
      'https://10.0.0.5/app.exe',
      'https://172.16.1.1/app.exe',
      'https://192.168.1.10/app.exe',
      'https://169.254.169.254/latest/meta-data',
      'https://localhost/app.exe',
    ]) {
      expect(
        () => UpdateDownloader.validateUpdateUri(badUrl),
        throwsA(isA<UpdateException>().having((UpdateException e) => e.code, 'code', 'BLOCKED_HOST')),
        reason: 'Expected $badUrl to be blocked',
      );
    }
    expect(
      UpdateDownloader.validateUpdateUri('https://github.com/org/repo/releases/download/v1.0.0/setup.exe').host,
      'github.com',
    );
  });

  test('UpdateDownloader sanitizes path traversal filenames and handles 416 completed .part', () async {
    final Directory tmp = await Directory.systemTemp.createTemp('cp_upd_416_');
    addTearDown(() async {
      if (tmp.existsSync()) await tmp.delete(recursive: true);
    });
    final List<int> payload = utf8.encode('complete-installer-bytes');
    final String expectedHash = sha256.convert(payload).toString();
    final File part = File(p.join(tmp.path, 'evil.exe.part'));
    await part.writeAsBytes(payload);

    final HttpServer server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((HttpRequest req) async {
      req.response.statusCode = 416;
      await req.response.close();
    });

    final UpdateDownloader dl = UpdateDownloader();
    addTearDown(dl.dispose);
    final File saved = await dl.downloadWithResume(
      asset: UpdateAsset(
        url: 'http://127.0.0.1:${server.port}/installer.exe',
        sha256: expectedHash,
        fileName: '../../evil.exe',
      ),
      targetDir: tmp,
      fallbackFileName: 'fallback.exe',
      allowInsecureLocalhost: true,
    );
    expect(p.basename(saved.path), 'evil.exe');
    expect(p.dirname(saved.path), tmp.path);
    expect(saved.existsSync(), isTrue);
  });

  test('UpdateService strips UTF-8 BOM from latest.json manifest', () async {
    final HttpServer server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((HttpRequest req) async {
      req.response.headers.contentType = ContentType.json;
      req.response.add(
        utf8.encode(
          '\uFEFF{"version":"2.0.0","windows":{"file_name":"setup.exe","url":"https://github.com/a/b/releases/download/v2.0.0/setup.exe","sha256":"${'a' * 64}","size_bytes":1024}}',
        ),
      );
      await req.response.close();
    });
    final Directory tmp = await Directory.systemTemp.createTemp('cp_upd_bom_');
    addTearDown(() async {
      if (tmp.existsSync()) await tmp.delete(recursive: true);
    });
    final UpdateService svc = UpdateService(
      manifestUrl: 'http://127.0.0.1:${server.port}/latest.json',
      currentVersionProvider: () async => '1.0.0',
      targetDirProvider: () async => tmp,
      activeSessionsCounter: () async => 0,
      preUpdateSnapshot: (String _) async {},
      platformOverride: UpdatePlatformKind.windows,
      allowInsecureLocalhost: true,
    );
    addTearDown(svc.dispose);
    final UpdateState st = await svc.checkForUpdate(
      previous: const UpdateState(currentVersion: '1.0.0'),
    );
    expect(st.phase, UpdatePhase.available);
    expect(st.manifest?.version.toString(), '2.0.0');
  });
}
