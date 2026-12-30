import 'dart:convert';

import 'package:classico_pro/core/database/app_database.dart';

/// Typed domain exception for tournaments (caught cleanly by `on Exception`).
class TournamentException implements Exception {
  const TournamentException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => message;
}

/// Supported tournament formats matching DB CHECK constraint.
enum TournamentMode {
  cup('cup', 'كأس (خروج المغلوب)'),
  league('league', 'دوري كامل'),
  groupsKnockout('groups_knockout', 'مجموعات + إقصائيات');

  const TournamentMode(this.dbValue, this.labelAr);
  final String dbValue;
  final String labelAr;

  static TournamentMode fromDb(String raw) => switch (raw) {
    'league' => TournamentMode.league,
    'groups_knockout' => TournamentMode.groupsKnockout,
    _ => TournamentMode.cup,
  };
}

/// Tournament lifecycle statuses matching DB CHECK constraint.
enum TournamentStatus {
  registration('registration', 'التسجيل مفتوح'),
  running('running', 'قيد اللعب'),
  knockout('knockout', 'الأدوار الإقصائية'),
  completed('completed', 'مكتملة'),
  archived('archived', 'مؤرشفة');

  const TournamentStatus(this.dbValue, this.labelAr);
  final String dbValue;
  final String labelAr;

  static TournamentStatus fromDb(String raw) => switch (raw) {
    'running' => TournamentStatus.running,
    'knockout' => TournamentStatus.knockout,
    'completed' => TournamentStatus.completed,
    'archived' => TournamentStatus.archived,
    _ => TournamentStatus.registration,
  };
}

/// Prize entry stored in `tournaments.prizes_json`.
class TournamentPrize {
  const TournamentPrize({
    required this.rankLabel,
    required this.amountPiasters,
    this.note = '',
  });

  final String rankLabel;
  final int amountPiasters;
  final String note;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'rank_label': rankLabel,
    'amount_piasters': amountPiasters,
    'note': note,
  };

  static List<TournamentPrize> decodeList(String raw) {
    try {
      final Object? parsed = jsonDecode(raw);
      if (parsed is! List) return const <TournamentPrize>[];
      return parsed
          .whereType<Map<String, dynamic>>()
          .map(
            (Map<String, dynamic> m) => TournamentPrize(
              rankLabel: (m['rank_label'] as String? ?? '').trim(),
              amountPiasters: (m['amount_piasters'] as num?)?.toInt() ?? 0,
              note: (m['note'] as String? ?? '').trim(),
            ),
          )
          .where((TournamentPrize p) => p.rankLabel.isNotEmpty)
          .toList(growable: false);
    } on FormatException {
      return const <TournamentPrize>[];
    }
  }

  static String encodeList(List<TournamentPrize> list) =>
      jsonEncode(list.map((TournamentPrize p) => p.toJson()).toList());
}

/// Payment channel configuration stored in `tournaments.payment_methods_json`.
class TournamentPaymentConfig {
  const TournamentPaymentConfig({
    this.allowCash = true,
    this.instapayHandle = '',
    this.walletNumber = '',
  });

  final bool allowCash;
  final String instapayHandle;
  final String walletNumber;

  String toJsonString() => jsonEncode(<String, dynamic>{
    'cash': allowCash,
    'instapay': instapayHandle.trim(),
    'wallet': walletNumber.trim(),
  });

  static TournamentPaymentConfig decode(String raw) {
    try {
      final Object? parsed = jsonDecode(raw);
      if (parsed is! Map<String, dynamic>) {
        return const TournamentPaymentConfig();
      }
      return TournamentPaymentConfig(
        allowCash: parsed['cash'] as bool? ?? true,
        instapayHandle: (parsed['instapay'] as String? ?? '').trim(),
        walletNumber: (parsed['wallet'] as String? ?? '').trim(),
      );
    } on FormatException {
      return const TournamentPaymentConfig();
    }
  }
}

/// Single computed row in league or group standings table.
class StandingRow {
  const StandingRow({
    required this.player,
    required this.played,
    required this.wins,
    required this.draws,
    required this.losses,
    required this.goalsFor,
    required this.goalsAgainst,
    required this.points,
    this.groupIndex,
  });

  final TournamentPlayerRow player;
  final int played;
  final int wins;
  final int draws;
  final int losses;
  final int goalsFor;
  final int goalsAgainst;
  final int points;
  final int? groupIndex;

  int get goalDiff => goalsFor - goalsAgainst;
}

/// Symmetric knockout bracket layout (`leftRounds` + `centerFinal` + `rightRounds`).
class SymmetricBracketView {
  const SymmetricBracketView({
    required this.leftRounds,
    required this.rightRounds,
    required this.finalMatch,
  });

  /// Rounds ordered from outer left round toward semifinal left.
  final List<List<TournamentMatchRow>> leftRounds;

  /// Rounds ordered from semifinal right toward outer right round.
  final List<List<TournamentMatchRow>> rightRounds;

  final TournamentMatchRow? finalMatch;
}

/// Accurate financial summary for a tournament.
/// BUG FIX #4: Pending (unapproved) & rejected players are NEVER counted in
/// `remainingReceivablePiasters`!
class TournamentFinancialSummary {
  const TournamentFinancialSummary({
    required this.collectedPiasters,
    required this.refundedPiasters,
    required this.archivedSweptPiasters,
    required this.remainingReceivablePiasters,
    required this.approvedCount,
    required this.pendingCount,
    required this.rejectedCount,
  });

  final int collectedPiasters;
  final int refundedPiasters;
  final int archivedSweptPiasters;
  final int remainingReceivablePiasters;
  final int approvedCount;
  final int pendingCount;
  final int rejectedCount;

  int get netRevenuePiasters => collectedPiasters - refundedPiasters;
  int get unsweptPiasters => netRevenuePiasters - archivedSweptPiasters;
}

/// Full hydrated view-model for the selected tournament.
class TournamentDetailVm {
  const TournamentDetailVm({
    required this.tournament,
    required this.players,
    required this.matches,
    required this.payments,
    required this.prizes,
    required this.paymentConfig,
    required this.summary,
    required this.leagueStandings,
    required this.groupStandings,
    required this.symmetricBracket,
  });

  final TournamentRow tournament;
  final List<TournamentPlayerRow> players;
  final List<TournamentMatchRow> matches;
  final List<TournamentPaymentRow> payments;
  final List<TournamentPrize> prizes;
  final TournamentPaymentConfig paymentConfig;
  final TournamentFinancialSummary summary;
  final List<StandingRow> leagueStandings;
  final Map<int, List<StandingRow>> groupStandings;
  final SymmetricBracketView? symmetricBracket;

  TournamentMode get mode => TournamentMode.fromDb(tournament.mode);
  TournamentStatus get status => TournamentStatus.fromDb(tournament.status);

  List<TournamentPlayerRow> get approvedPlayers => players
      .where(
        (TournamentPlayerRow p) =>
            p.deletedAt == null && p.approvalStatus == 'approved',
      )
      .toList(growable: false);

  List<TournamentPlayerRow> get pendingPlayers => players
      .where(
        (TournamentPlayerRow p) =>
            p.deletedAt == null && p.approvalStatus == 'pending',
      )
      .toList(growable: false);

  Set<int> get takenLogoIds => players
      .where(
        (TournamentPlayerRow p) =>
            p.deletedAt == null && p.approvalStatus != 'rejected',
      )
      .map((TournamentPlayerRow p) => p.logoId)
      .toSet();

  Map<String, TournamentPlayerRow> get playersById =>
      <String, TournamentPlayerRow>{
        for (final TournamentPlayerRow p in players) p.id: p,
      };

  bool get allGroupMatchesCompleted {
    final List<TournamentMatchRow> grp = matches
        .where((TournamentMatchRow m) => m.stage == 'group' && m.deletedAt == null)
        .toList(growable: false);
    return grp.isNotEmpty && grp.every((TournamentMatchRow m) => m.isCompleted);
  }

  bool get hasKnockoutMatches => matches.any(
    (TournamentMatchRow m) => m.stage == 'knockout' && m.deletedAt == null,
  );

  TournamentPlayerRow? get champion {
    if (mode == TournamentMode.league) {
      if (status != TournamentStatus.completed &&
          status != TournamentStatus.archived) {
        return null;
      }
      return leagueStandings.isNotEmpty ? leagueStandings.first.player : null;
    }
    final TournamentMatchRow? fin = symmetricBracket?.finalMatch;
    if (fin == null || !fin.isCompleted || fin.winnerId == null) return null;
    return playersById[fin.winnerId!];
  }

  TournamentPlayerRow? get runnerUp {
    if (mode == TournamentMode.league) {
      if (status != TournamentStatus.completed &&
          status != TournamentStatus.archived) {
        return null;
      }
      return leagueStandings.length >= 2 ? leagueStandings[1].player : null;
    }
    final TournamentMatchRow? fin = symmetricBracket?.finalMatch;
    if (fin == null || !fin.isCompleted || fin.winnerId == null) return null;
    final String? loserId = fin.winnerId == fin.playerAId
        ? fin.playerBId
        : fin.playerAId;
    return loserId != null ? playersById[loserId] : null;
  }

  TournamentPlayerRow? get thirdPlace {
    if (mode == TournamentMode.league) {
      if (status != TournamentStatus.completed &&
          status != TournamentStatus.archived) {
        return null;
      }
      return leagueStandings.length >= 3 ? leagueStandings[2].player : null;
    }
    return null;
  }
}

/// Top-level controller state.
class TournamentsState {
  const TournamentsState({
    this.tournaments = const <TournamentRow>[],
    this.selectedId,
    this.selectedDetail,
    this.allPayments = const <TournamentPaymentRow>[],
    this.isLoading = false,
    this.errorMessage,
    this.publicBaseUrl = 'https://classico-pro.github.io/tournaments/register',
  });

  final List<TournamentRow> tournaments;
  final String? selectedId;
  final TournamentDetailVm? selectedDetail;
  final List<TournamentPaymentRow> allPayments;
  final bool isLoading;
  final String? errorMessage;
  final String publicBaseUrl;

  String publicRegistrationUrl(String publicSlug) {
    final String sep = publicBaseUrl.contains('?') ? '&' : '?';
    return '$publicBaseUrl${sep}slug=${Uri.encodeQueryComponent(publicSlug)}';
  }

  TournamentsState copyWith({
    List<TournamentRow>? tournaments,
    String? selectedId,
    TournamentDetailVm? selectedDetail,
    bool clearSelection = false,
    List<TournamentPaymentRow>? allPayments,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
    String? publicBaseUrl,
  }) {
    return TournamentsState(
      tournaments: tournaments ?? this.tournaments,
      selectedId: clearSelection ? null : (selectedId ?? this.selectedId),
      selectedDetail: clearSelection
          ? null
          : (selectedDetail ?? this.selectedDetail),
      allPayments: allPayments ?? this.allPayments,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      publicBaseUrl: publicBaseUrl ?? this.publicBaseUrl,
    );
  }
}
