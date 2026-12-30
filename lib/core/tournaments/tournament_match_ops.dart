import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/tournaments/tournament_bracket_engine.dart';
import 'package:classico_pro/core/tournaments/tournament_models.dart';
import 'package:classico_pro/core/tournaments/tournament_mutations_helper.dart';
import 'package:drift/drift.dart';

/// Transactional match lifecycle operations separated to keep controller lean.
abstract final class TournamentMatchOps {
  static Future<void> startTournament({
    required AppDatabase db,
    required StaffSession session,
    required String tournamentId,
  }) async {
    await db.transaction(() async {
      final TournamentRow t = await (db.select(db.tournaments)
            ..where(
              ($TournamentsTable tbl) =>
                  tbl.tenantId.equals(session.tenantId) & tbl.id.equals(tournamentId),
            ))
          .getSingle();
      final List<TournamentPlayerRow> approved = await (db.select(db.tournamentPlayers)
            ..where(
              ($TournamentPlayersTable p) =>
                  p.tournamentId.equals(tournamentId) &
                  p.deletedAt.isNull() &
                  p.approvalStatus.equals('approved'),
            )
            ..orderBy(<OrderingTerm Function($TournamentPlayersTable)>[
              ($TournamentPlayersTable p) => OrderingTerm.asc(p.createdAt),
            ]))
          .get();
      if (approved.length < 2) {
        throw const TournamentException('TOO_FEW_PLAYERS', 'يلزم لاعبان معتمدان على الأقل لبدء البطولة.');
      }

      final DateTime nowUtc = DateTime.now().toUtc();
      for (int i = 0; i < approved.length; i++) {
        await (db.update(db.tournamentPlayers)
              ..where(($TournamentPlayersTable p) => p.id.equals(approved[i].id)))
            .write(TournamentPlayersCompanion(seedOrder: Value<int>(i + 1)));
      }
      final List<String> ids = approved.map((TournamentPlayerRow p) => p.id).toList();
      final TournamentMode mode = TournamentMode.fromDb(t.mode);

      if (mode == TournamentMode.cup) {
        int sized = 2;
        while (sized < ids.length) {
          sized <<= 1;
        }
        final List<TournamentMatchDraft> bracket =
            TournamentBracketEngine.buildKnockoutBracket(
              tenantId: session.tenantId,
              tournamentId: tournamentId,
              seededPlayerIds: ids,
              bracketSizeOverride: sized,
            );
        await insertMatchDrafts(db, bracket, nowUtc);
      } else if (mode == TournamentMode.league) {
        final List<TournamentMatchDraft> fixtures =
            TournamentBracketEngine.buildRoundRobin(
              tenantId: session.tenantId,
              tournamentId: tournamentId,
              stage: 'league',
              playerIds: ids,
            );
        await insertMatchDrafts(db, fixtures, nowUtc);
      } else {
        final Map<int, List<String>> groups =
            TournamentBracketEngine.assignSerpentineGroups(
              playerIds: ids,
              groupsCount: t.groupsCount ?? 2,
              maxPlayersPerGroup: t.playersPerGroup,
            );
        for (final MapEntry<int, List<String>> e in groups.entries) {
          for (final String pid in e.value) {
            await (db.update(db.tournamentPlayers)
                  ..where(($TournamentPlayersTable p) => p.id.equals(pid)))
                .write(TournamentPlayersCompanion(groupIndex: Value<int>(e.key)));
          }
          final List<TournamentMatchDraft> fixtures =
              TournamentBracketEngine.buildRoundRobin(
                tenantId: session.tenantId,
                tournamentId: tournamentId,
                stage: 'group',
                groupIndex: e.key,
                playerIds: e.value,
              );
          await insertMatchDrafts(db, fixtures, nowUtc);
        }
      }

      await (db.update(db.tournaments)
            ..where(($TournamentsTable tbl) => tbl.id.equals(tournamentId)))
          .write(
            TournamentsCompanion(
              status: const Value<String>('running'),
              isRegistrationOpen: const Value<bool>(false),
              updatedAt: Value<DateTime>(nowUtc),
            ),
          );
    });
  }

  static Future<void> recordMatchResult({
    required AppDatabase db,
    required StaffSession session,
    required String tournamentId,
    required String matchId,
    required int scoreA,
    required int scoreB,
    int? penaltiesA,
    int? penaltiesB,
    String refereeName = '',
  }) async {
    await db.transaction(() async {
      final TournamentRow t = await (db.select(db.tournaments)
            ..where(
              ($TournamentsTable tbl) =>
                  tbl.tenantId.equals(session.tenantId) & tbl.id.equals(tournamentId),
            ))
          .getSingle();
      final TournamentMatchRow m = await (db.select(db.tournamentMatches)
            ..where(($TournamentMatchesTable tbl) => tbl.id.equals(matchId)))
          .getSingle();
      if (m.playerAId == null || m.playerBId == null) {
        throw const TournamentException('MATCH_INCOMPLETE', 'المباراة غير مكتملة الطرفين بعد.');
      }
      if (m.stage == 'knockout' && m.nextMatchId != null) {
        final TournamentMatchRow? nextRow = await (db.select(db.tournamentMatches)
              ..where(($TournamentMatchesTable tbl) => tbl.id.equals(m.nextMatchId!)))
            .getSingleOrNull();
        if (nextRow != null && nextRow.isCompleted && m.isCompleted) {
          throw const TournamentException(
            'DOWNSTREAM_COMPLETED',
            'لا يمكن تعديل نتيجة هذه المباراة بعد اكتمال المباراة التالية في الشجرة.',
          );
        }
      }
      String? winnerId;
      if (scoreA > scoreB) {
        winnerId = m.playerAId;
      } else if (scoreB > scoreA) {
        winnerId = m.playerBId;
      } else if (m.stage == 'knockout') {
        if (penaltiesA == null || penaltiesB == null || penaltiesA == penaltiesB) {
          throw const TournamentException(
            'PENALTIES_REQUIRED',
            'في الأدوار الإقصائية يلزم تحديد فائز بركلات الترجيح.',
          );
        }
        winnerId = penaltiesA > penaltiesB ? m.playerAId : m.playerBId;
      }

      final DateTime nowUtc = DateTime.now().toUtc();
      await (db.update(db.tournamentMatches)
            ..where(($TournamentMatchesTable tbl) => tbl.id.equals(matchId)))
          .write(
            TournamentMatchesCompanion(
              scoreA: Value<int>(scoreA),
              scoreB: Value<int>(scoreB),
              penaltiesA: Value<int?>(penaltiesA),
              penaltiesB: Value<int?>(penaltiesB),
              winnerId: Value<String?>(winnerId),
              refereeName: Value<String>(refereeName.trim()),
              isCompleted: const Value<bool>(true),
              playedAt: Value<DateTime>(nowUtc),
              updatedAt: Value<DateTime>(nowUtc),
            ),
          );

      if (m.stage == 'knockout' && winnerId != null && m.nextMatchId != null) {
        await (db.update(db.tournamentMatches)
              ..where(($TournamentMatchesTable tbl) => tbl.id.equals(m.nextMatchId!)))
            .write(
              m.nextMatchSlot == 'a'
                  ? TournamentMatchesCompanion(
                      playerAId: Value<String>(winnerId),
                      updatedAt: Value<DateTime>(nowUtc),
                    )
                  : TournamentMatchesCompanion(
                      playerBId: Value<String>(winnerId),
                      updatedAt: Value<DateTime>(nowUtc),
                    ),
            );
      }

      final List<TournamentMatchRow> remaining = await (db.select(db.tournamentMatches)
            ..where(
              ($TournamentMatchesTable tbl) =>
                  tbl.tournamentId.equals(tournamentId) &
                  tbl.deletedAt.isNull() &
                  tbl.isCompleted.equals(false),
            ))
          .get();
      final bool isCupDone = m.stage == 'knockout' && m.nextMatchId == null;
      final bool isLeagueDone = t.mode == 'league' && remaining.isEmpty;
      if (isCupDone || isLeagueDone) {
        await (db.update(db.tournaments)
              ..where(($TournamentsTable tbl) => tbl.id.equals(tournamentId)))
            .write(
              TournamentsCompanion(
                status: const Value<String>('completed'),
                completedAt: Value<DateTime>(nowUtc),
                updatedAt: Value<DateTime>(nowUtc),
              ),
            );
      }
    });
  }

  static Future<void> advanceToKnockoutStage({
    required AppDatabase db,
    required StaffSession session,
    required String tournamentId,
  }) async {
    final TournamentDetailVm? detail =
        await hydrateTournamentDetail(db, session.tenantId, tournamentId);
    if (detail == null) throw const TournamentException('NOT_FOUND', 'البطولة غير موجودة.');
    if (!detail.allGroupMatchesCompleted) {
      throw const TournamentException('GROUPS_INCOMPLETE', 'أكمل جميع مباريات المجموعات أولاً.');
    }
    if (detail.hasKnockoutMatches) {
      throw const TournamentException('KO_EXISTS', 'تم إنشاء الأدوار الإقصائية بالفعل.');
    }
    final int qCount = detail.tournament.qualifiersCount ?? 4;
    final List<String> qualifiers = TournamentBracketEngine.crossSeedQualifiers(
      groupStandings: detail.groupStandings,
      qualifiersCount: qCount,
    );
    final DateTime nowUtc = DateTime.now().toUtc();
    await db.transaction(() async {
      final List<TournamentMatchDraft> ko =
          TournamentBracketEngine.buildKnockoutBracket(
            tenantId: session.tenantId,
            tournamentId: tournamentId,
            seededPlayerIds: qualifiers,
            bracketSizeOverride: qCount,
          );
      await insertMatchDrafts(db, ko, nowUtc);
      await (db.update(db.tournaments)
            ..where(($TournamentsTable tbl) => tbl.id.equals(tournamentId)))
          .write(
            TournamentsCompanion(
              status: const Value<String>('knockout'),
              updatedAt: Value<DateTime>(nowUtc),
            ),
          );
    });
  }
}
