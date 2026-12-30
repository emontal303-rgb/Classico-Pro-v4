import 'dart:convert';
import 'dart:io';

import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/security/access_control_service.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/tournaments/tournament_controller.dart';
import 'package:classico_pro/core/tournaments/tournament_models.dart';
import 'package:classico_pro/core/updates/update_downloader.dart';
import 'package:classico_pro/core/updates/update_models.dart';
import 'package:classico_pro/core/updates/update_service.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;

class _TestStaffNotifier extends ActiveStaffSessionController {
  _TestStaffNotifier(this._session);
  final StaffSession? _session;
  @override
  StaffSession? build() => _session;
}

class _ActiveLicenseNotifier extends LicenseService {
  @override
  LicenseState build() => const LicenseState(
    status: LicenseStatus.licensedActive,
    deviceSerial: 'CP-WIN-TEST-0000-0000-0001',
  );
}

ProviderContainer _makeContainer(AppDatabase db, StaffSession session, {bool readOnly = false}) {
  final ProviderContainer c = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      activeStaffSessionProvider.overrideWith(() => _TestStaffNotifier(session)),
      licenseProvider.overrideWith(_ActiveLicenseNotifier.new),
    ],
  );
  if (readOnly) c.read(readOnlyBranchViewProvider.notifier).setReadOnly(true);
  return c;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('Sprint 7 RBAC blocks unauthorized staff & read-only branch from mutations', () async {
    final AppDatabase db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.into(db.tenants).insert(TenantsCompanion.insert(
      id: 't1', businessName: const Value<String>('Cafe'), masterDeviceSerial: 'M1',
    ));
    final StaffSession viewOnly = StaffSession(
      userId: 'u-waiter', tenantId: 't1', branchId: 'b1',
      username: 'w', displayName: 'ويتر', role: 'cashier',
      isProtectedAdmin: false, businessName: 'Cafe',
      permissions: RbacCatalog.allHidden(),
    );
    final ProviderContainer c = _makeContainer(db, viewOnly);
    addTearDown(c.dispose);
    final TournamentsController ctrl = c.read(tournamentsProvider.notifier);

    await expectLater(
      () => ctrl.createTournament(
        title: 'Unauthorized', mode: TournamentMode.cup, entryFeePiasters: 5000, maxPlayers: 4,
      ),
      throwsA(isA<TournamentException>()),
    );
    await expectLater(
      () => ctrl.archiveTournament('any'),
      throwsA(isA<TournamentException>()),
    );
    await expectLater(
      () => ctrl.deleteTournament('any'),
      throwsA(isA<TournamentException>()),
    );
  });

  test('Sprint 7 double-refund idempotency & per-method refund reversals (1020/1030)', () async {
    final AppDatabase db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.into(db.tenants).insert(TenantsCompanion.insert(
      id: 't1', businessName: const Value<String>('Cafe'), masterDeviceSerial: 'M1',
    ));
    await db.into(db.branches).insert(BranchesCompanion.insert(
      id: 'b1', tenantId: 't1', name: 'Main', code: const Value<String>('MAIN'),
    ));
    await db.into(db.users).insert(UsersCompanion.insert(
      id: 'u1', tenantId: 't1', username: 'admin',
      displayName: const Value<String>('Admin'),
      role: const Value<String>('admin'),
      passwordHash: 'hash',
    ));
    final StaffSession admin = StaffSession(
      userId: 'u1', tenantId: 't1', branchId: 'b1',
      username: 'admin', displayName: 'Admin', role: 'admin',
      isProtectedAdmin: true, businessName: 'Cafe',
      permissions: RbacCatalog.allFull(),
    );
    final ProviderContainer c = _makeContainer(db, admin);
    addTearDown(c.dispose);
    final TournamentsController ctrl = c.read(tournamentsProvider.notifier);

    final String tid = await ctrl.createTournament(
      title: 'Cup', mode: TournamentMode.cup, entryFeePiasters: 15000, maxPlayers: 4,
    );
    await ctrl.addManualPlayer(
      tournamentId: tid, fullName: 'Ali', nickname: 'Ali',
      paidPiasters: 10000, paymentMethod: 'instapay',
    );
    final String pid = c.read(tournamentsProvider).selectedDetail!.players.first.id;
    await ctrl.collectRemainingPayment(
      tournamentId: tid, playerId: pid, amountPiasters: 5000, method: 'wallet',
    );

    // Calling rejectPendingPlayer twice MUST refund only once, reversing 1030 & 1020!
    await ctrl.rejectPendingPlayer(tournamentId: tid, playerId: pid);
    await ctrl.rejectPendingPlayer(tournamentId: tid, playerId: pid);

    final List<TournamentPaymentRow> pays = await db.select(db.tournamentPayments).get();
    final int refunds = pays.where((TournamentPaymentRow p) => p.amountPiasters < 0).length;
    expect(refunds, 2); // One -10000 instapay + one -5000 wallet (NOT duplicated!)

    final List<LedgerAccountRow> accounts = await db.select(db.ledgerAccounts).get();
    final Map<String, String> codeById = <String, String>{
      for (final LedgerAccountRow a in accounts) a.id: a.code,
    };
    final List<JournalLineRow> lines = await db.select(db.journalLines).get();
    int sumFor(String code) => lines
        .where((JournalLineRow l) => codeById[l.accountId] == code)
        .fold(0, (int acc, JournalLineRow l) => acc + l.amountPiasters);
    expect(sumFor(LedgerAccountCodes.instapay), 0);
    expect(sumFor(LedgerAccountCodes.vodafoneCash), 0);
    expect(sumFor(LedgerAccountCodes.cashDrawer), 0);
    expect(sumFor(LedgerAccountCodes.tournamentRevenue), 0);

    // Calling deleteTournament twice is strictly idempotent.
    await ctrl.deleteTournament(tid);
    await ctrl.deleteTournament(tid);
    expect((await db.select(db.tournamentPayments).get()).length, pays.length);
  });

  test('Sprint 8 blocks HTTPS->HTTP redirect downgrade & strips UTF-8 BOM in latest.json', () async {
    final MockClient redirectClient = MockClient.streaming(
      (http.BaseRequest req, http.ByteStream body) async {
        expect(req.followRedirects, isFalse);
        return http.StreamedResponse(
          const Stream<List<int>>.empty(),
          302,
          headers: const <String, String>{'location': 'http://evil.example.com/setup.exe'},
        );
      },
    );
    final UpdateService redirSvc = UpdateService(
      manifestUrl: 'https://github.com/org/repo/releases/latest/download/latest.json',
      currentVersionProvider: () async => '0.1.0',
      targetDirProvider: () async => Directory.systemTemp,
      activeSessionsCounter: () async => 0,
      preUpdateSnapshot: (String _) async {},
      client: redirectClient,
      platformOverride: UpdatePlatformKind.windows,
      allowInsecureLocalhost: false,
    );
    addTearDown(redirSvc.dispose);
    await expectLater(
      redirSvc.checkForUpdate,
      throwsA(isA<UpdateException>().having((UpdateException e) => e.code, 'code', 'INSECURE_URL')),
    );

    final List<int> bomJson = <int>[
      0xEF, 0xBB, 0xBF,
      ...utf8.encode(jsonEncode(<String, Object?>{
        'version': '2.0.0',
        'min_supported_version': '2.0.0',
        'notes': 'BOM test',
      })),
    ];
    final MockClient bomClient = MockClient.streaming(
      (http.BaseRequest req, http.ByteStream body) async => http.StreamedResponse(
        Stream<List<int>>.value(bomJson),
        200,
      ),
    );
    final UpdateService bomSvc = UpdateService(
      manifestUrl: 'https://github.com/org/repo/releases/latest/download/latest.json',
      currentVersionProvider: () async => '1.0.0',
      targetDirProvider: () async => Directory.systemTemp,
      activeSessionsCounter: () async => 0,
      preUpdateSnapshot: (String _) async {},
      client: bomClient,
      platformOverride: UpdatePlatformKind.windows,
      allowInsecureLocalhost: false,
    );
    addTearDown(bomSvc.dispose);
    final UpdateState st = await bomSvc.checkForUpdate();
    // Forced update without platform asset must report failed (never silent upToDate!).
    expect(st.phase, UpdatePhase.failed);
    expect(st.isForced, isTrue);
  });

  test('Sprint 8 Content-Range mismatch restarts from 0 & resolveAndroidAsset rejects unknown ABI', () async {
    final UpdateManifest manifest = UpdateManifest.fromJson(<String, Object?>{
      'version': '1.0.0',
      'android': <String, Object?>{
        'arm64-v8a': <String, Object?>{
          'url': 'https://github.com/org/repo/app.apk',
          'sha256': 'a' * 64,
        },
      },
    });
    expect(manifest.resolveAndroidAsset(const <String>['armeabi-v7a']), isNull);

    final Directory tmp = await Directory.systemTemp.createTemp('cp_range_fix_');
    addTearDown(() async { if (tmp.existsSync()) await tmp.delete(recursive: true); });
    final List<int> full = utf8.encode('CLEAN_FULL_PAYLOAD_0123456789');
    final String expectedSha = sha256.convert(full).toString().toLowerCase();
    final File part = File(p.join(tmp.path, 'pkg.bin.part'));
    await part.writeAsBytes(utf8.encode('STALE'), flush: true);

    int calls = 0;
    final MockClient client = MockClient.streaming(
      (http.BaseRequest req, http.ByteStream body) async {
        calls++;
        if (calls == 1) {
          // Proxy lies and returns Content-Range starting at 0 instead of 5!
          return http.StreamedResponse(
            Stream<List<int>>.value(full),
            206,
            headers: const <String, String>{'content-range': 'bytes 0-28/29'},
          );
        }
        return http.StreamedResponse(Stream<List<int>>.value(full), 200);
      },
    );
    final UpdateDownloader dl = UpdateDownloader(client: client);
    addTearDown(dl.dispose);
    final File out = await dl.downloadWithResume(
      asset: UpdateAsset(
        url: 'https://github.com/org/repo/pkg.bin',
        sha256: expectedSha,
        sizeBytes: full.length,
      ),
      targetDir: tmp,
      fallbackFileName: 'pkg.bin',
    );
    expect(calls, 2);
    expect(out.readAsBytesSync(), full);
  });
}
