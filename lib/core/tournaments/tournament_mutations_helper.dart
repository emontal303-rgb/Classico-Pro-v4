import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/tournaments/tournament_bracket_engine.dart';
import 'package:classico_pro/core/tournaments/tournament_models.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

const Uuid _tUuid = Uuid();

/// Helper hydrating a [TournamentDetailVm] from Drift rows.
Future<TournamentDetailVm?> hydrateTournamentDetail(
  AppDatabase db,
  String tenantId,
  String tournamentId,
) async {
  final TournamentRow? t = await (db.select(db.tournaments)
        ..where(
          ($TournamentsTable tbl) =>
              tbl.tenantId.equals(tenantId) &
              tbl.id.equals(tournamentId) &
              tbl.deletedAt.isNull(),
        ))
      .getSingleOrNull();
  if (t == null) return null;

  final List<TournamentPlayerRow> players = await (db.select(
    db.tournamentPlayers,
  )
        ..where(
          ($TournamentPlayersTable tbl) =>
              tbl.tenantId.equals(tenantId) &
              tbl.tournamentId.equals(tournamentId),
        )
        ..orderBy(<OrderingTerm Function($TournamentPlayersTable)>[
          ($TournamentPlayersTable tbl) => OrderingTerm.asc(tbl.seedOrder),
          ($TournamentPlayersTable tbl) => OrderingTerm.asc(tbl.createdAt),
        ]))
      .get();

  final List<TournamentMatchRow> matches = await (db.select(
    db.tournamentMatches,
  )
        ..where(
          ($TournamentMatchesTable tbl) =>
              tbl.tenantId.equals(tenantId) &
              tbl.tournamentId.equals(tournamentId) &
              tbl.deletedAt.isNull(),
        )
        ..orderBy(<OrderingTerm Function($TournamentMatchesTable)>[
          ($TournamentMatchesTable tbl) => OrderingTerm.asc(tbl.roundNumber),
          ($TournamentMatchesTable tbl) => OrderingTerm.asc(tbl.matchOrder),
        ]))
      .get();

  final List<TournamentPaymentRow> payments = await (db.select(
    db.tournamentPayments,
  )
        ..where(
          ($TournamentPaymentsTable tbl) =>
              tbl.tenantId.equals(tenantId) &
              tbl.tournamentId.equals(tournamentId),
        )
        ..orderBy(<OrderingTerm Function($TournamentPaymentsTable)>[
          ($TournamentPaymentsTable tbl) => OrderingTerm.desc(tbl.occurredAt),
        ]))
      .get();

  int collected = 0;
  int refunded = 0;
  int swept = 0;
  for (final TournamentPaymentRow p in payments) {
    if (p.amountPiasters >= 0) {
      collected += p.amountPiasters;
    } else {
      refunded += p.amountPiasters.abs();
    }
    if (p.isArchivedSweep) swept += p.amountPiasters;
  }

  // BUG FIX #4: Pending & rejected players are NEVER counted in remaining debt!
  int approvedCount = 0;
  int pendingCount = 0;
  int rejectedCount = 0;
  int remaining = 0;
  for (final TournamentPlayerRow pl in players) {
    if (pl.approvalStatus == 'rejected' || pl.deletedAt != null) {
      if (pl.approvalStatus == 'rejected') rejectedCount++;
      continue;
    }
    if (pl.approvalStatus == 'approved') {
      approvedCount++;
      if (t.entryFeePiasters > pl.paidPiasters) {
        remaining += t.entryFeePiasters - pl.paidPiasters;
      }
    } else {
      pendingCount++;
    }
  }

  final TournamentMode mode = TournamentMode.fromDb(t.mode);
  final List<StandingRow> leagueStandings = mode == TournamentMode.league
      ? TournamentBracketEngine.computeStandings(
          players: players,
          matches: matches,
        )
      : const <StandingRow>[];

  final Map<int, List<StandingRow>> groupStandings = <int, List<StandingRow>>{};
  if (mode == TournamentMode.groupsKnockout) {
    final Set<int> groupIndices = <int>{
      for (final TournamentPlayerRow p in players)
        if (p.deletedAt == null &&
            p.approvalStatus == 'approved' &&
            p.groupIndex != null)
          p.groupIndex!,
    };
    final List<int> sortedKeys = groupIndices.toList()..sort();
    for (final int g in sortedKeys) {
      groupStandings[g] = TournamentBracketEngine.computeStandings(
        players: players,
        matches: matches,
        groupIndex: g,
      );
    }
  }

  final SymmetricBracketView? bracket =
      mode == TournamentMode.league
          ? null
          : TournamentBracketEngine.buildSymmetricBracket(matches);

  return TournamentDetailVm(
    tournament: t,
    players: players,
    matches: matches,
    payments: payments,
    prizes: TournamentPrize.decodeList(t.prizesJson),
    paymentConfig: TournamentPaymentConfig.decode(t.paymentMethodsJson),
    summary: TournamentFinancialSummary(
      collectedPiasters: collected,
      refundedPiasters: refunded,
      archivedSweptPiasters: swept,
      remainingReceivablePiasters: remaining,
      approvedCount: approvedCount,
      pendingCount: pendingCount,
      rejectedCount: rejectedCount,
    ),
    leagueStandings: leagueStandings,
    groupStandings: groupStandings,
    symmetricBracket: bracket,
  );
}

/// Inserts a tournament payment row and its balanced double-entry journal entry.
Future<void> recordTournamentPaymentAndJournal({
  required AppDatabase db,
  required PostingService posting,
  required String tenantId,
  required String? branchId,
  required String tournamentId,
  required String tournamentTitle,
  required String playerId,
  required String playerNickname,
  required int amountPiasters,
  required String method,
  required String processedByUserId,
  required String notes,
  required DateTime nowUtc,
}) async {
  if (amountPiasters == 0) return;
  final String paymentId = _tUuid.v4();
  final bool isRefund = amountPiasters < 0 || method == 'refund';
  final int absAmount = amountPiasters.abs();
  final String assetCode = LedgerAccountCodes.assetAccountForPaymentMethod(
    method == 'refund' ? 'cash' : method,
  );
  final String dbMethod = isRefund ? 'refund' : method;

  await db.into(db.tournamentPayments).insert(
    TournamentPaymentsCompanion.insert(
      id: paymentId,
      tenantId: tenantId,
      tournamentId: tournamentId,
      playerId: playerId,
      amountPiasters: isRefund ? -absAmount : absAmount,
      method: Value<String>(dbMethod),
      processedByUserId: Value<String>(processedByUserId),
      notes: Value<String>(notes),
      occurredAt: Value<DateTime>(nowUtc),
      createdAt: Value<DateTime>(nowUtc),
      updatedAt: Value<DateTime>(nowUtc),
    ),
  );

  await posting.ensureDefaultAccounts(tenantId);
  await posting.postEntry(
    tenantId: tenantId,
    branchId: branchId,
    entryKind: isRefund ? 'reversal' : 'tournament_fee',
    originalEntryKind: isRefund ? 'tournament_fee' : null,
    memo: isRefund
        ? 'استرداد اشتراك بطولة «$tournamentTitle» — $playerNickname'
        : 'اشتراك بطولة «$tournamentTitle» — $playerNickname',
    processedByUserId: processedByUserId,
    sourceEntityType: 'tournament_payment',
    sourceEntityId: paymentId,
    postedAtUtc: nowUtc,
    lines: isRefund
        ? <JournalLineDraft>[
            JournalLineDraft(
              accountCode: LedgerAccountCodes.tournamentRevenue,
              amountPiasters: absAmount,
              lineMemo: 'رد إيراد بطولة',
            ),
            JournalLineDraft(
              accountCode: assetCode,
              amountPiasters: -absAmount,
              lineMemo: 'رد نقدي للاعب',
            ),
          ]
        : <JournalLineDraft>[
            JournalLineDraft(
              accountCode: assetCode,
              amountPiasters: absAmount,
              lineMemo: 'تحصيل رسم بطولة',
            ),
            JournalLineDraft(
              accountCode: LedgerAccountCodes.tournamentRevenue,
              amountPiasters: -absAmount,
              lineMemo: 'إيراد بطولة',
            ),
          ],
  );
}

/// Computes each player's net collected amount **grouped by original payment
/// method** (`cash`/`wallet`/`instapay`) and reverses the exact original asset
/// account (`1010`/`1020`/`1030`) instead of always draining Cash Drawer `1010`.
Future<int> refundPlayerNetPaymentsByMethod({
  required AppDatabase db,
  required PostingService posting,
  required String tenantId,
  required String? branchId,
  required String tournamentId,
  required String tournamentTitle,
  required String playerId,
  required String playerNickname,
  required String processedByUserId,
  required String notes,
  required DateTime nowUtc,
  required int fallbackPaidPiasters,
}) async {
  final List<TournamentPaymentRow> rows = await (db.select(
    db.tournamentPayments,
  )
        ..where(
          ($TournamentPaymentsTable p) =>
              p.tenantId.equals(tenantId) &
              p.tournamentId.equals(tournamentId) &
              p.playerId.equals(playerId),
        ))
      .get();

  final Map<String, int> byMethod = <String, int>{};
  int netTotal = 0;
  for (final TournamentPaymentRow r in rows) {
    netTotal += r.amountPiasters;
    if (r.amountPiasters > 0) {
      byMethod[r.method] = (byMethod[r.method] ?? 0) + r.amountPiasters;
    }
  }

  // Already fully refunded (idempotency guard).
  if (rows.isNotEmpty && netTotal <= 0) return 0;

  if (rows.isEmpty) {
    if (fallbackPaidPiasters <= 0) return 0;
    await recordTournamentPaymentAndJournal(
      db: db, posting: posting, tenantId: tenantId, branchId: branchId,
      tournamentId: tournamentId, tournamentTitle: tournamentTitle,
      playerId: playerId, playerNickname: playerNickname,
      amountPiasters: -fallbackPaidPiasters, method: 'cash',
      processedByUserId: processedByUserId, notes: notes, nowUtc: nowUtc,
    );
    return fallbackPaidPiasters;
  }

  // Allocate net refundable total proportionally across original payment methods
  // (`cash` / `instapay` / `wallet`).
  int remaining = netTotal;
  int refunded = 0;
  for (final MapEntry<String, int> e in byMethod.entries) {
    if (remaining <= 0) break;
    final int chunk = e.value < remaining ? e.value : remaining;
    if (chunk <= 0) continue;
    remaining -= chunk;
    refunded += chunk;
    await recordTournamentPaymentAndJournal(
      db: db, posting: posting, tenantId: tenantId, branchId: branchId,
      tournamentId: tournamentId, tournamentTitle: tournamentTitle,
      playerId: playerId, playerNickname: playerNickname,
      amountPiasters: -chunk, method: e.key,
      processedByUserId: processedByUserId, notes: notes, nowUtc: nowUtc,
    );
  }
  return refunded;
}

/// Inserts generated [TournamentMatchDraft] rows into Drift.
Future<void> insertMatchDrafts(
  AppDatabase db,
  List<TournamentMatchDraft> drafts,
  DateTime nowUtc,
) async {
  for (final TournamentMatchDraft d in drafts) {
    await db.into(db.tournamentMatches).insert(
      TournamentMatchesCompanion.insert(
        id: d.id,
        tenantId: d.tenantId,
        tournamentId: d.tournamentId,
        stage: d.stage,
        groupIndex: Value<int?>(d.groupIndex),
        roundNumber: Value<int>(d.roundNumber),
        matchOrder: Value<int>(d.matchOrder),
        playerAId: Value<String?>(d.playerAId),
        playerBId: Value<String?>(d.playerBId),
        scoreA: Value<int?>(d.scoreA),
        scoreB: Value<int?>(d.scoreB),
        winnerId: Value<String?>(d.winnerId),
        isBye: Value<bool>(d.isBye),
        isCompleted: Value<bool>(d.isCompleted),
        nextMatchId: Value<String?>(d.nextMatchId),
        nextMatchSlot: Value<String?>(d.nextMatchSlot),
        playedAt: Value<DateTime?>(d.isCompleted ? nowUtc : null),
        createdAt: Value<DateTime>(nowUtc),
        updatedAt: Value<DateTime>(nowUtc),
      ),
    );
  }
}

/// Generates a short random non-guessable `public_slug` completely independent
/// of `tenant_id` or `machine_id` (fixes critical QR security vulnerability #1!).
String generateSafePublicSlug(String title) {
  final String rand = _tUuid.v4().replaceAll('-', '').substring(0, 10);
  final String clean = title
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  final String prefix = clean.isEmpty ? 'cup' : (clean.length > 14 ? clean.substring(0, 14) : clean);
  return '$prefix-$rand';
}
