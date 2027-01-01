import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/operations/operations_providers.dart';
import 'package:classico_pro/core/security/access_control_service.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/sync/sync_controller.dart';
import 'package:classico_pro/core/tournaments/tournament_match_ops.dart';
import 'package:classico_pro/core/tournaments/tournament_models.dart';
import 'package:classico_pro/core/tournaments/tournament_mutations_helper.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

/// Riverpod v3 controller managing tournaments lifecycle, RBAC enforcement,
/// idempotent per-method double-entry refunds, tombstones, and non-destructive archival.
class TournamentsController extends Notifier<TournamentsState> {
  static const Uuid _uuid = Uuid();

  AppDatabase get _db => ref.read(appDatabaseProvider);
  PostingService get _posting => ref.read(postingServiceProvider);
  StaffSession? get _session => ref.read(activeStaffSessionProvider);

  @override
  TournamentsState build() => const TournamentsState();

  Future<void> refresh({String? selectId}) async {
    final StaffSession? s = _session;
    if (s == null) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final List<TournamentRow> rows = await (_db.select(_db.tournaments)
            ..where(($TournamentsTable t) => t.tenantId.equals(s.tenantId) & t.deletedAt.isNull())
            ..orderBy(<OrderingTerm Function($TournamentsTable)>[
              ($TournamentsTable t) => OrderingTerm.desc(t.createdAt),
            ]))
          .get();
      final List<TournamentPaymentRow> allPay = await (_db.select(_db.tournamentPayments)
            ..where(($TournamentPaymentsTable p) => p.tenantId.equals(s.tenantId))
            ..orderBy(<OrderingTerm Function($TournamentPaymentsTable)>[
              ($TournamentPaymentsTable p) => OrderingTerm.desc(p.occurredAt),
            ]))
          .get();
      final String? nextId = selectId ??
          ((state.selectedId != null && rows.any((TournamentRow r) => r.id == state.selectedId))
              ? state.selectedId
              : rows.firstOrNull?.id);
      final TournamentDetailVm? detail =
          nextId == null ? null : await hydrateTournamentDetail(_db, s.tenantId, nextId);
      if (!ref.mounted) return;
      state = state.copyWith(
        tournaments: rows, selectedId: nextId, selectedDetail: detail,
        clearSelection: nextId == null, allPayments: allPay, isLoading: false,
      );
    } on Exception catch (e) {
      if (ref.mounted) state = state.copyWith(isLoading: false, errorMessage: '$e');
    }
  }

  void _sync() {
    try {
      ref.read(syncProvider.notifier).scheduleSyncAfterLocalWrite();
    } on Object {
      // Sync engine may be uninitialized in headless unit tests.
    }
  }

  Future<void> selectTournament(String id) => refresh(selectId: id);

  Future<String> createTournament({
    required String title,
    required TournamentMode mode,
    required int entryFeePiasters,
    required int maxPlayers,
    int? groupsCount,
    int? playersPerGroup,
    int? qualifiersCount,
    List<TournamentPrize> prizes = const <TournamentPrize>[],
    TournamentPaymentConfig paymentConfig = const TournamentPaymentConfig(),
  }) async {
    final StaffSession s = _requireOpsEdit();
    final String cleanTitle = title.trim();
    if (cleanTitle.isEmpty) throw const TournamentException('INVALID_TITLE', 'اسم البطولة مطلوب.');

    final int resolvedMax = mode == TournamentMode.groupsKnockout
        ? ((groupsCount ?? 2) * (playersPerGroup ?? 4)).clamp(4, 64)
        : maxPlayers.clamp(2, 64);
    final String id = _uuid.v4();
    final DateTime nowUtc = DateTime.now().toUtc();
    await _db.into(_db.tournaments).insert(TournamentsCompanion.insert(
      id: id, tenantId: s.tenantId, branchId: Value<String?>(s.branchId),
      publicSlug: generateSafePublicSlug(cleanTitle), title: cleanTitle,
      mode: mode.dbValue, status: const Value<String>('registration'),
      entryFeePiasters: Value<int>(entryFeePiasters.clamp(0, 100000000)),
      maxPlayers: resolvedMax,
      groupsCount: Value<int?>(mode == TournamentMode.groupsKnockout ? (groupsCount ?? 2) : null),
      playersPerGroup: Value<int?>(mode == TournamentMode.groupsKnockout ? (playersPerGroup ?? 4) : null),
      qualifiersCount: Value<int?>(mode == TournamentMode.groupsKnockout ? (qualifiersCount ?? 4) : null),
      prizesJson: Value<String>(TournamentPrize.encodeList(prizes)),
      paymentMethodsJson: Value<String>(paymentConfig.toJsonString()),
      isRegistrationOpen: const Value<bool>(true),
      createdAt: Value<DateTime>(nowUtc), updatedAt: Value<DateTime>(nowUtc),
    ));
    await refresh(selectId: id);
    _sync();
    return id;
  }

  Future<void> addManualPlayer({
    required String tournamentId,
    required String fullName,
    required String nickname,
    String? phone,
    int logoId = 0,
    int paidPiasters = 0,
    String paymentMethod = 'cash',
  }) async {
    final StaffSession s = _requireOpsEdit();
    final String cleanNick = nickname.trim();
    final String cleanName = fullName.trim().isEmpty ? cleanNick : fullName.trim();
    if (cleanNick.isEmpty) throw const TournamentException('INVALID_NAME', 'لقب اللاعب مطلوب.');

    await _db.transaction(() async {
      final TournamentRow t = await _requireActiveTournament(s.tenantId, tournamentId);
      if (t.status != 'registration') {
        throw const TournamentException('REGISTRATION_CLOSED', 'التسجيل مغلق بعد بدء البطولة.');
      }
      final int approvedCount = await _countApprovedPlayers(s.tenantId, tournamentId);
      if (approvedCount >= t.maxPlayers) {
        throw const TournamentException('TOURNAMENT_FULL', 'اكتمل العدد الأقصى للاعبين في البطولة.');
      }
      final int safePaid = paidPiasters.clamp(0, t.entryFeePiasters);
      final String payStatus = t.entryFeePiasters == 0
          ? 'free'
          : (safePaid >= t.entryFeePiasters ? 'full' : (safePaid > 0 ? 'partial' : 'pending'));
      final String playerId = _uuid.v4();
      final DateTime nowUtc = DateTime.now().toUtc();
      await _db.into(_db.tournamentPlayers).insert(TournamentPlayersCompanion.insert(
        id: playerId, tenantId: s.tenantId, tournamentId: tournamentId,
        fullName: cleanName, nickname: cleanNick,
        phone: Value<String?>(phone?.trim().isEmpty == true ? null : phone?.trim()),
        logoId: Value<int>(logoId.clamp(0, 63)),
        approvalStatus: const Value<String>('approved'),
        paymentStatus: Value<String>(payStatus), paidPiasters: Value<int>(safePaid),
        createdAt: Value<DateTime>(nowUtc), updatedAt: Value<DateTime>(nowUtc),
      ));
      if (safePaid > 0) {
        await recordTournamentPaymentAndJournal(db: _db, posting: _posting, tenantId: s.tenantId, branchId: s.branchId, tournamentId: tournamentId, tournamentTitle: t.title, playerId: playerId, playerNickname: cleanNick, amountPiasters: safePaid, method: paymentMethod, processedByUserId: s.userId, notes: 'تسجيل يدوي', nowUtc: nowUtc);
      }
    });
    await refresh(selectId: tournamentId); _sync();
  }

  Future<void> approvePendingPlayer({
    required String tournamentId,
    required String playerId,
    required int paidPiasters,
    String paymentMethod = 'cash',
  }) async {
    final StaffSession s = _requireOpsEdit();
    await _db.transaction(() async {
      final TournamentRow t = await _requireActiveTournament(s.tenantId, tournamentId);
      final TournamentPlayerRow p = await _requirePlayer(s.tenantId, playerId);
      if (p.deletedAt != null || p.approvalStatus == 'rejected') {
        throw const TournamentException('PLAYER_REJECTED', 'لا يمكن قبول لاعب مرفوض أو محذوف.');
      }
      if (p.approvalStatus == 'approved') return;
      if (t.status != 'registration') {
        throw const TournamentException('REGISTRATION_CLOSED', 'التسجيل مغلق بعد بدء البطولة.');
      }
      if (await _countApprovedPlayers(s.tenantId, tournamentId) >= t.maxPlayers) {
        throw const TournamentException('TOURNAMENT_FULL', 'اكتمل العدد الأقصى للاعبين.');
      }
      final int delta = paidPiasters.clamp(0, (t.entryFeePiasters - p.paidPiasters).clamp(0, t.entryFeePiasters));
      final int nextPaid = p.paidPiasters + delta;
      final String payStatus = t.entryFeePiasters == 0
          ? 'free'
          : (nextPaid >= t.entryFeePiasters ? 'full' : (nextPaid > 0 ? 'partial' : 'pending'));
      final DateTime nowUtc = DateTime.now().toUtc();
      await (_db.update(_db.tournamentPlayers)..where(($TournamentPlayersTable tbl) => tbl.id.equals(playerId)))
          .write(TournamentPlayersCompanion(
            approvalStatus: const Value<String>('approved'), paymentStatus: Value<String>(payStatus),
            paidPiasters: Value<int>(nextPaid), updatedAt: Value<DateTime>(nowUtc),
          ));
      if (delta > 0) {
        await recordTournamentPaymentAndJournal(db: _db, posting: _posting, tenantId: s.tenantId, branchId: s.branchId, tournamentId: tournamentId, tournamentTitle: t.title, playerId: playerId, playerNickname: p.nickname, amountPiasters: delta, method: paymentMethod, processedByUserId: s.userId, notes: 'تأكيد قبول اللاعب', nowUtc: nowUtc);
      }
    });
    await refresh(selectId: tournamentId); _sync();
  }

  Future<void> rejectPendingPlayer({
    required String tournamentId,
    required String playerId,
    bool refundIfPaid = true,
  }) async {
    final StaffSession s = _requireOpsEdit();
    await _db.transaction(() async {
      final TournamentRow t = await _requireActiveTournament(s.tenantId, tournamentId);
      final TournamentPlayerRow p = await _requirePlayer(s.tenantId, playerId);
      // Idempotency guard: prevent double refunds if called twice!
      if (p.approvalStatus == 'rejected' || p.deletedAt != null) return;
      if (p.approvalStatus == 'approved' && t.status != 'registration') {
        throw const TournamentException('MATCHES_ACTIVE', 'لا يمكن حذف لاعب معتمد بعد بدء المباريات.');
      }
      final DateTime nowUtc = DateTime.now().toUtc();
      await (_db.update(_db.tournamentPlayers)..where(($TournamentPlayersTable tbl) => tbl.id.equals(playerId)))
          .write(TournamentPlayersCompanion(
            approvalStatus: const Value<String>('rejected'),
            deletedAt: Value<DateTime?>(nowUtc), updatedAt: Value<DateTime>(nowUtc),
          ));
      if (refundIfPaid && p.paidPiasters > 0) {
        await refundPlayerNetPaymentsByMethod(db: _db, posting: _posting, tenantId: s.tenantId, branchId: s.branchId, tournamentId: tournamentId, tournamentTitle: t.title, playerId: playerId, playerNickname: p.nickname, processedByUserId: s.userId, notes: 'رد مبلغ لاعب مرفوض/محذوف', nowUtc: nowUtc, fallbackPaidPiasters: p.paidPiasters);
      }
    });
    await refresh(selectId: tournamentId); _sync();
  }

  Future<void> collectRemainingPayment({
    required String tournamentId,
    required String playerId,
    required int amountPiasters,
    String method = 'cash',
  }) async {
    final StaffSession s = _requireOpsEdit();
    await _db.transaction(() async {
      final TournamentRow t = await _requireActiveTournament(s.tenantId, tournamentId);
      final TournamentPlayerRow p = await _requirePlayer(s.tenantId, playerId);
      if (p.deletedAt != null || p.approvalStatus == 'rejected') {
        throw const TournamentException('PLAYER_REJECTED', 'لا يمكن التحصيل من لاعب مرفوض.');
      }
      final int remaining = (t.entryFeePiasters - p.paidPiasters).clamp(0, t.entryFeePiasters);
      if (amountPiasters <= 0 || amountPiasters > remaining) {
        throw const TournamentException('INVALID_AMOUNT', 'المبلغ يجب أن يكون بين 0.01 والمتبقي المستحق فقط.');
      }
      final int nextPaid = p.paidPiasters + amountPiasters;
      final DateTime nowUtc = DateTime.now().toUtc();
      await (_db.update(_db.tournamentPlayers)..where(($TournamentPlayersTable tbl) => tbl.id.equals(playerId)))
          .write(TournamentPlayersCompanion(
            paidPiasters: Value<int>(nextPaid),
            paymentStatus: Value<String>(nextPaid >= t.entryFeePiasters ? 'full' : 'partial'),
            updatedAt: Value<DateTime>(nowUtc),
          ));
      await recordTournamentPaymentAndJournal(db: _db, posting: _posting, tenantId: s.tenantId, branchId: s.branchId, tournamentId: tournamentId, tournamentTitle: t.title, playerId: playerId, playerNickname: p.nickname, amountPiasters: amountPiasters, method: method, processedByUserId: s.userId, notes: 'تحصيل سداد متبقٍ', nowUtc: nowUtc);
    });
    await refresh(selectId: tournamentId);
    _sync();
  }

  Future<void> startTournament(String tournamentId) async {
    await TournamentMatchOps.startTournament(db: _db, session: _requireOpsEdit(), tournamentId: tournamentId);
    await refresh(selectId: tournamentId);
    _sync();
  }

  Future<void> recordMatchResult({
    required String tournamentId, required String matchId, required int scoreA, required int scoreB,
    int? penaltiesA, int? penaltiesB, String refereeName = '',
  }) async {
    await TournamentMatchOps.recordMatchResult(
      db: _db, session: _requireOpsEdit(), tournamentId: tournamentId, matchId: matchId,
      scoreA: scoreA, scoreB: scoreB, penaltiesA: penaltiesA, penaltiesB: penaltiesB, refereeName: refereeName,
    );
    await refresh(selectId: tournamentId);
    _sync();
  }

  Future<void> advanceToKnockoutStage(String tournamentId) async {
    await TournamentMatchOps.advanceToKnockoutStage(db: _db, session: _requireOpsEdit(), tournamentId: tournamentId);
    await refresh(selectId: tournamentId);
    _sync();
  }

  Future<void> forceComplete(String tournamentId) async {
    final StaffSession s = _requireAdmin();
    final DateTime nowUtc = DateTime.now().toUtc();
    await (_db.update(_db.tournaments)
          ..where(($TournamentsTable t) => t.id.equals(tournamentId) & t.tenantId.equals(s.tenantId) & t.deletedAt.isNull()))
        .write(TournamentsCompanion(
          status: const Value<String>('completed'), isRegistrationOpen: const Value<bool>(false),
          completedAt: Value<DateTime>(nowUtc), updatedAt: Value<DateTime>(nowUtc),
        ));
    await refresh(selectId: tournamentId);
    _sync();
  }

  Future<void> archiveTournament(String tournamentId) async {
    final StaffSession s = _requireArchiveEdit();
    final DateTime nowUtc = DateTime.now().toUtc();
    await (_db.update(_db.tournaments)
          ..where(($TournamentsTable t) => t.id.equals(tournamentId) & t.tenantId.equals(s.tenantId) & t.deletedAt.isNull()))
        .write(TournamentsCompanion(
          status: const Value<String>('archived'), isArchived: const Value<bool>(true),
          isRegistrationOpen: const Value<bool>(false), updatedAt: Value<DateTime>(nowUtc),
        ));
    await refresh(selectId: tournamentId);
    _sync();
  }

  Future<void> sweepUnsweptAccounts({String? tournamentId}) async {
    final StaffSession s = _requireArchiveEdit();
    final DateTime nowUtc = DateTime.now().toUtc();
    await (_db.update(_db.tournamentPayments)..where(($TournamentPaymentsTable p) {
      Expression<bool> pred = p.tenantId.equals(s.tenantId) & p.isArchivedSweep.equals(false);
      if (tournamentId != null) pred = pred & p.tournamentId.equals(tournamentId);
      return pred;
    })).write(TournamentPaymentsCompanion(
      isArchivedSweep: const Value<bool>(true), updatedAt: Value<DateTime>(nowUtc),
    ));
    await refresh(selectId: state.selectedId);
  }

  Future<void> deleteTournament(String tournamentId) async {
    final StaffSession s = _requireAdmin();
    await _db.transaction(() async {
      final TournamentRow? t = await (_db.select(_db.tournaments)
            ..where(($TournamentsTable tbl) => tbl.tenantId.equals(s.tenantId) & tbl.id.equals(tournamentId)))
          .getSingleOrNull();
      // Idempotency guard: never double-refund an already deleted tournament!
      if (t == null || t.deletedAt != null) return;
      final DateTime nowUtc = DateTime.now().toUtc();
      final List<TournamentPlayerRow> paidPlayers = await (_db.select(_db.tournamentPlayers)
            ..where(($TournamentPlayersTable p) =>
                p.tournamentId.equals(tournamentId) & p.deletedAt.isNull() & p.paidPiasters.isBiggerThanValue(0)))
          .get();
      for (final TournamentPlayerRow p in paidPlayers) {
        if (p.approvalStatus == 'rejected') continue;
        await refundPlayerNetPaymentsByMethod(db: _db, posting: _posting, tenantId: s.tenantId, branchId: s.branchId, tournamentId: tournamentId, tournamentTitle: t.title, playerId: p.id, playerNickname: p.nickname, processedByUserId: s.userId, notes: 'استرداد تلقائي عند حذف البطولة', nowUtc: nowUtc, fallbackPaidPiasters: p.paidPiasters);
      }
      await (_db.update(_db.tournaments)..where(($TournamentsTable tbl) => tbl.id.equals(tournamentId)))
          .write(TournamentsCompanion(
            deletedAt: Value<DateTime>(nowUtc), isRegistrationOpen: const Value<bool>(false),
            updatedAt: Value<DateTime>(nowUtc),
          ));
    });
    await refresh();
    _sync();
  }

  StaffSession _requireSession() =>
      _session ?? (throw const TournamentException('UNAUTHENTICATED', 'يلزم تسجيل الدخول أولاً.'));

  void _requireWritableBranch() {
    if (ref.read(readOnlyBranchViewProvider)) {
      throw const TournamentException('READ_ONLY_BRANCH', 'وضع الاطلاع فقط مفعّل أثناء استعراض فرع آخر.');
    }
  }

  StaffSession _requireOpsEdit() {
    final StaffSession s = _requireSession();
    _requireWritableBranch();
    if (!ref.read(accessControlProvider).canEdit('monitoring')) {
      throw const TournamentException('FORBIDDEN', 'ليست لديك صلاحية إدارة البطولات.');
    }
    return s;
  }

  StaffSession _requireArchiveEdit() {
    final StaffSession s = _requireSession();
    _requireWritableBranch();
    if (!ref.read(accessControlProvider).canEdit('archive_tournaments')) {
      throw const TournamentException('FORBIDDEN', 'تحتاج صلاحية أرشيف وحسابات البطولات.');
    }
    return s;
  }

  StaffSession _requireAdmin() {
    final StaffSession s = _requireSession();
    _requireWritableBranch();
    if (!s.isAdmin) {
      throw const TournamentException('ADMIN_ONLY', 'هذا الإجراء متاح للمدير فقط.');
    }
    return s;
  }

  Future<TournamentRow> _requireActiveTournament(String tenantId, String id) async {
    final TournamentRow? t = await (_db.select(_db.tournaments)
          ..where(($TournamentsTable tbl) => tbl.tenantId.equals(tenantId) & tbl.id.equals(id) & tbl.deletedAt.isNull()))
        .getSingleOrNull();
    return t ?? (throw const TournamentException('NOT_FOUND', 'البطولة غير موجودة أو تم حذفها.'));
  }

  Future<TournamentPlayerRow> _requirePlayer(String tenantId, String id) =>
      (_db.select(_db.tournamentPlayers)..where(($TournamentPlayersTable p) => p.tenantId.equals(tenantId) & p.id.equals(id)))
          .getSingle();

  Future<int> _countApprovedPlayers(String tenantId, String tournamentId) async {
    final QueryRow row = await _db.customSelect(
      "SELECT COUNT(*) AS cnt FROM tournament_players WHERE tenant_id = ? AND tournament_id = ? AND deleted_at IS NULL AND approval_status = 'approved';",
      variables: <Variable<Object>>[Variable.withString(tenantId), Variable.withString(tournamentId)],
    ).getSingle();
    return row.read<int>('cnt');
  }
}

final NotifierProvider<TournamentsController, TournamentsState>
tournamentsProvider = NotifierProvider<TournamentsController, TournamentsState>(TournamentsController.new);
