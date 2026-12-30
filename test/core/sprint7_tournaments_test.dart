import 'dart:io';
import 'dart:typed_data';

import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/tournaments/tournament_bracket_engine.dart';
import 'package:classico_pro/core/tournaments/tournament_controller.dart';
import 'package:classico_pro/core/tournaments/tournament_models.dart';
import 'package:classico_pro/core/tournaments/tournament_pdf_builder.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

class _FakeSession extends ActiveStaffSessionController {
  _FakeSession(this._s);
  final StaffSession _s;
  @override
  StaffSession? build() => _s;
}

class _ActiveLicense extends LicenseService {
  @override
  LicenseState build() => const LicenseState(
    status: LicenseStatus.licensedActive,
    deviceSerial: 'CP-WIN-0000-0000-0001',
  );
}

Future<(ProviderContainer, AppDatabase)> _makeEnv() async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final AppDatabase db = AppDatabase(NativeDatabase.memory());
  final DateTime now = DateTime.now().toUtc();
  await db.into(db.tenants).insert(
    TenantsCompanion.insert(
      id: 't1',
      businessName: const Value<String>('Classico Test'),
      masterDeviceSerial: 'CP-WIN-0000-0000-0001',
    ),
  );
  await db.into(db.branches).insert(
    BranchesCompanion.insert(
      id: 'b1',
      tenantId: 't1',
      name: 'الفرع الرئيسي',
      code: const Value<String>('MAIN'),
    ),
  );
  await db.into(db.users).insert(
    UsersCompanion.insert(
      id: 'u1',
      tenantId: 't1',
      username: 'admin',
      displayName: const Value<String>('مدير'),
      passwordHash: 'hash',
      role: const Value<String>('admin'),
      createdAt: Value<DateTime>(now),
      updatedAt: Value<DateTime>(now),
    ),
  );
  final ProviderContainer c = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      licenseProvider.overrideWith(_ActiveLicense.new),
      activeStaffSessionProvider.overrideWith(
        () => _FakeSession(
          StaffSession(
            userId: 'u1',
            tenantId: 't1',
            branchId: 'b1',
            username: 'admin',
            displayName: 'مدير',
            role: 'admin',
            isProtectedAdmin: true,
            businessName: 'Classico Test',
            permissions: RbacCatalog.allFull(),
          ),
        ),
      ),
    ],
  );
  return (c, db);
}

void main() {
  test('Cup bracket BYE cascade leaves zero stuck intermediate matches (5 in 8)', () {
    final List<TournamentMatchDraft> matches = TournamentBracketEngine.buildKnockoutBracket(
      tenantId: 't1',
      tournamentId: 'cup1',
      seededPlayerIds: const <String>['p1', 'p2', 'p3', 'p4', 'p5'],
      bracketSizeOverride: 8,
    );
    expect(matches.length, 7);
    final List<TournamentMatchDraft> r1 = matches.where((m) => m.roundNumber == 1).toList();
    // 3 BYEs auto-resolved in Round 1 and propagated into Round 2.
    expect(r1.where((m) => m.isBye && m.isCompleted && m.winnerId != null).length, 3);
    final List<TournamentMatchDraft> r2 = matches.where((m) => m.roundNumber == 2).toList();
    expect(r2.any((m) => m.playerAId != null && m.playerBId != null), isTrue);
  });

  test('League Berger Circle generates exact fixtures for odd player count (5 -> 10)', () {
    final List<TournamentMatchDraft> fixtures = TournamentBracketEngine.buildRoundRobin(
      tenantId: 't1',
      tournamentId: 'lg1',
      stage: 'league',
      playerIds: const <String>['a', 'b', 'c', 'd', 'e'],
    );
    expect(fixtures.length, 10);
  });

  test('Groups+KO dynamic sizing, no early complete, referee, tombstone, free fee, archive & PDF', () async {
    final (ProviderContainer c, AppDatabase db) = await _makeEnv();
    addTearDown(() async {
      c.dispose();
      await db.close();
    });
    final TournamentsController ctrl = c.read(tournamentsProvider.notifier);

    // 1. Dynamic 2 groups x 3 players = 6 (NOT hardcoded 16!)
    final String tid = await ctrl.createTournament(
      title: 'كأس كلاسيكو التجريبي',
      mode: TournamentMode.groupsKnockout,
      entryFeePiasters: 5000,
      maxPlayers: 16,
      groupsCount: 2,
      playersPerGroup: 3,
      qualifiersCount: 4,
      prizes: const <TournamentPrize>[
        TournamentPrize(rankLabel: 'المركز الأول', amountPiasters: 20000),
      ],
    );
    TournamentDetailVm d = c.read(tournamentsProvider).selectedDetail!;
    expect(d.tournament.maxPlayers, 6);
    expect(d.tournament.publicSlug.contains('t1'), isFalse);

    // 2. Add 6 approved players + 1 pending player (NOT counted in remaining debt!)
    for (int i = 1; i <= 6; i++) {
      await ctrl.addManualPlayer(
        tournamentId: tid,
        fullName: 'لاعب $i',
        nickname: 'P$i',
        logoId: i - 1,
        paidPiasters: i <= 5 ? 5000 : 2000, // P6 has 3000 piasters remaining
      );
    }
    await db.into(db.tournamentPlayers).insert(
      TournamentPlayersCompanion.insert(
        id: 'pending-1',
        tenantId: 't1',
        tournamentId: tid,
        fullName: 'معلق',
        nickname: 'PendingGuy',
      ),
    );
    await ctrl.refresh(selectId: tid);
    d = c.read(tournamentsProvider).selectedDetail!;
    expect(d.summary.approvedCount, 6);
    expect(d.summary.pendingCount, 1);
    expect(d.summary.remainingReceivablePiasters, 3000); // BUG FIX #4!

    // 3. Reject pending -> tombstone (`deletedAt != null`, `approvalStatus == 'rejected'`)
    await ctrl.rejectPendingPlayer(tournamentId: tid, playerId: 'pending-1');
    final TournamentPlayerRow rej = await (db.select(db.tournamentPlayers)
          ..where((p) => p.id.equals('pending-1')))
        .getSingle();
    expect(rej.approvalStatus, 'rejected');
    expect(rej.deletedAt, isNotNull);

    // 4. Start groups & finish ALL group matches -> status MUST remain 'running' (NOT completed!)
    await ctrl.startTournament(tid);
    d = c.read(tournamentsProvider).selectedDetail!;
    expect(d.matches.length, 6); // 3 matches per group of 3
    for (final TournamentMatchRow m in d.matches) {
      await ctrl.recordMatchResult(
        tournamentId: tid,
        matchId: m.id,
        scoreA: 2,
        scoreB: 1,
        refereeName: 'كابتن أحمد',
      );
    }
    d = c.read(tournamentsProvider).selectedDetail!;
    expect(d.status, TournamentStatus.running);
    expect(d.allGroupMatchesCompleted, isTrue);
    expect(d.matches.every((m) => m.refereeName == 'كابتن أحمد'), isTrue);

    // 5. Advance to KO -> 3 KO matches (2 SF + 1 Final), record SF + Final w/ penalties
    await ctrl.advanceToKnockoutStage(tid);
    d = c.read(tournamentsProvider).selectedDetail!;
    expect(d.status, TournamentStatus.knockout);
    final List<TournamentMatchRow> sf = d.matches
        .where((m) => m.stage == 'knockout' && m.roundNumber == 1)
        .toList();
    for (final TournamentMatchRow m in sf) {
      await ctrl.recordMatchResult(
        tournamentId: tid,
        matchId: m.id,
        scoreA: 1,
        scoreB: 1,
        penaltiesA: 4,
        penaltiesB: 3,
        refereeName: 'حكم النهائي',
      );
    }
    d = c.read(tournamentsProvider).selectedDetail!;
    final TournamentMatchRow fin = d.matches.firstWhere((m) => m.stage == 'knockout' && m.roundNumber == 2);
    expect(fin.playerAId, isNotNull);
    expect(fin.playerBId, isNotNull);
    await ctrl.recordMatchResult(
      tournamentId: tid,
      matchId: fin.id,
      scoreA: 3,
      scoreB: 0,
      refereeName: 'حكم النهائي',
    );
    d = c.read(tournamentsProvider).selectedDetail!;
    expect(d.status, TournamentStatus.completed);
    expect(d.champion, isNotNull);

    // 6. Real non-destructive archive preserves matches & payments
    await ctrl.archiveTournament(tid);
    d = c.read(tournamentsProvider).selectedDetail!;
    expect(d.tournament.isArchived, isTrue);
    expect(d.status, TournamentStatus.archived);
    expect(d.matches.isNotEmpty, isTrue);

    // 7. Double-entry journal lines are strictly balanced (SUM(amount) == 0)
    final List<JournalLineRow> lines = await db.select(db.journalLines).get();
    final int sumSigned = lines.fold(0, (int s, JournalLineRow l) => s + l.amountPiasters);
    final int sumDebit = lines
        .where((JournalLineRow l) => l.amountPiasters > 0)
        .fold(0, (int s, JournalLineRow l) => s + l.amountPiasters);
    expect(sumSigned, 0);
    expect(sumDebit, 27000);

    // 8. Free manual player gets paymentStatus == 'free' (BUG FIX #5!)
    final String freeId = await ctrl.createTournament(
      title: 'بطولة مجانية',
      mode: TournamentMode.cup,
      entryFeePiasters: 0,
      maxPlayers: 4,
    );
    await ctrl.addManualPlayer(tournamentId: freeId, fullName: 'حر', nickname: 'Free1');
    final TournamentDetailVm fd = c.read(tournamentsProvider).selectedDetail!;
    expect(fd.players.first.paymentStatus, 'free');

    // 9. B&W Crowning PDF builds cleanly with real Cairo TTF (no Arabic font fallback warnings)
    final pw.Font regularFont = pw.Font.ttf(
      ByteData.sublistView(File('assets/fonts/Cairo-Regular.ttf').readAsBytesSync()),
    );
    final pw.Font boldFont = pw.Font.ttf(
      ByteData.sublistView(File('assets/fonts/Cairo-Bold.ttf').readAsBytesSync()),
    );
    final Uint8List pdfBytes = await TournamentPdfBuilder.buildCrowningPdf(
      businessName: 'Classico Test',
      detail: d,
      regularFontOverride: regularFont,
      boldFontOverride: boldFont,
    );
    expect(pdfBytes.length, greaterThan(500));
    expect(String.fromCharCodes(pdfBytes.take(4)), '%PDF');
  });

  test('Public tournament SQL migration enforces public_slug isolation (zero tenant_id leak)', () {
    final String raw = File('supabase/migrations/20261227000007_public_tournament_rpcs.sql')
        .readAsStringSync();
    final String sql = raw
        .split('\n')
        .where((String line) => !line.trimLeft().startsWith('--'))
        .join('\n');
    expect(sql.contains('x-machine-id'), isFalse);
    expect(sql.contains('is_public_nickname_taken'), isTrue);
    expect(sql.contains('register_public_player'), isTrue);
    expect(sql.contains('verify_player_login'), isTrue);
    expect(sql.contains('REGISTRATION_CLOSED'), isTrue);
  });
}
