import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/tournaments/tournament_models.dart';

/// Standings, symmetric bracket projection & cross-group qualifier seeding.
abstract final class TournamentStandingsEngine {
  /// Computes standings sorted by: Points -> Goal Diff -> Goals For ->
  /// Head-to-Head points -> Nickname (deterministic).
  static List<StandingRow> computeStandings({
    required List<TournamentPlayerRow> players,
    required List<TournamentMatchRow> matches,
    int? groupIndex,
  }) {
    final List<TournamentPlayerRow> scopedPlayers = players
        .where(
          (TournamentPlayerRow p) =>
              p.deletedAt == null &&
              p.approvalStatus == 'approved' &&
              (groupIndex == null || p.groupIndex == groupIndex),
        )
        .toList(growable: false);
    final Set<String> ids = scopedPlayers.map((TournamentPlayerRow p) => p.id).toSet();

    final Map<String, _MutableStat> stats = <String, _MutableStat>{
      for (final TournamentPlayerRow p in scopedPlayers) p.id: _MutableStat(p),
    };

    final List<TournamentMatchRow> played = matches
        .where(
          (TournamentMatchRow m) =>
              m.deletedAt == null &&
              m.isCompleted &&
              (groupIndex == null || m.groupIndex == groupIndex) &&
              m.playerAId != null &&
              m.playerBId != null &&
              ids.contains(m.playerAId!) &&
              ids.contains(m.playerBId!),
        )
        .toList(growable: false);

    for (final TournamentMatchRow m in played) {
      final int sa = m.scoreA ?? 0;
      final int sb = m.scoreB ?? 0;
      final _MutableStat a = stats[m.playerAId!]!;
      final _MutableStat b = stats[m.playerBId!]!;
      a.played++;
      b.played++;
      a.gf += sa;
      a.ga += sb;
      b.gf += sb;
      b.ga += sa;
      if (sa > sb) {
        a.wins++;
        a.points += 3;
        b.losses++;
      } else if (sb > sa) {
        b.wins++;
        b.points += 3;
        a.losses++;
      } else {
        a.draws++;
        b.draws++;
        a.points += 1;
        b.points += 1;
      }
    }

    final List<StandingRow> rows = stats.values
        .map(
          (_MutableStat s) => StandingRow(
            player: s.player,
            played: s.played,
            wins: s.wins,
            draws: s.draws,
            losses: s.losses,
            goalsFor: s.gf,
            goalsAgainst: s.ga,
            points: s.points,
            groupIndex: groupIndex,
          ),
        )
        .toList();

    rows.sort((StandingRow a, StandingRow b) {
      if (b.points != a.points) return b.points.compareTo(a.points);
      if (b.goalDiff != a.goalDiff) return b.goalDiff.compareTo(a.goalDiff);
      if (b.goalsFor != a.goalsFor) return b.goalsFor.compareTo(a.goalsFor);
      final int h2h = _headToHeadCompare(a.player.id, b.player.id, played);
      if (h2h != 0) return h2h;
      return a.player.nickname.toLowerCase().compareTo(
        b.player.nickname.toLowerCase(),
      );
    });
    return rows;
  }

  static int _headToHeadCompare(
    String idA,
    String idB,
    List<TournamentMatchRow> matches,
  ) {
    int ptsA = 0;
    int ptsB = 0;
    for (final TournamentMatchRow m in matches) {
      final bool ab = m.playerAId == idA && m.playerBId == idB;
      final bool ba = m.playerAId == idB && m.playerBId == idA;
      if (!ab && !ba) continue;
      final int sA = (ab ? m.scoreA : m.scoreB) ?? 0;
      final int sB = (ab ? m.scoreB : m.scoreA) ?? 0;
      if (sA > sB) {
        ptsA += 3;
      } else if (sB > sA) {
        ptsB += 3;
      } else {
        ptsA += 1;
        ptsB += 1;
      }
    }
    return ptsB.compareTo(ptsA);
  }

  /// Splits knockout matches into symmetric `leftRounds` + `centerFinal` + `rightRounds`.
  static SymmetricBracketView? buildSymmetricBracket(
    List<TournamentMatchRow> allMatches,
  ) {
    final List<TournamentMatchRow> ko = allMatches
        .where((TournamentMatchRow m) => m.stage == 'knockout' && m.deletedAt == null)
        .toList(growable: false);
    if (ko.isEmpty) return null;

    final Map<int, List<TournamentMatchRow>> byRound =
        <int, List<TournamentMatchRow>>{};
    int maxRound = 1;
    for (final TournamentMatchRow m in ko) {
      byRound.putIfAbsent(m.roundNumber, () => <TournamentMatchRow>[]).add(m);
      if (m.roundNumber > maxRound) maxRound = m.roundNumber;
    }
    for (final List<TournamentMatchRow> list in byRound.values) {
      list.sort(
        (TournamentMatchRow a, TournamentMatchRow b) =>
            a.matchOrder.compareTo(b.matchOrder),
      );
    }

    final TournamentMatchRow? finalMatch = byRound[maxRound]?.firstOrNull;
    final List<List<TournamentMatchRow>> left = <List<TournamentMatchRow>>[];
    final List<List<TournamentMatchRow>> right = <List<TournamentMatchRow>>[];

    for (int r = 1; r < maxRound; r++) {
      final List<TournamentMatchRow> rnd = byRound[r] ?? const <TournamentMatchRow>[];
      final int half = rnd.length ~/ 2;
      left.add(rnd.take(half).toList(growable: false));
      right.add(rnd.skip(half).toList(growable: false));
    }

    return SymmetricBracketView(
      leftRounds: left,
      rightRounds: right.reversed.toList(growable: false),
      finalMatch: finalMatch,
    );
  }

  /// Cross-seeds qualifiers from group standings (`1A, 2B, 1B, 2A...`).
  static List<String> crossSeedQualifiers({
    required Map<int, List<StandingRow>> groupStandings,
    required int qualifiersCount,
  }) {
    final List<int> keys = groupStandings.keys.toList()..sort();
    if (keys.isEmpty) return const <String>[];
    final int perGroup = (qualifiersCount / keys.length).ceil();
    final List<String> winners = <String>[];
    final List<String> runnersUp = <String>[];
    final List<String> extras = <String>[];

    for (final int g in keys) {
      final List<StandingRow> rows = groupStandings[g] ?? const <StandingRow>[];
      if (rows.isNotEmpty) winners.add(rows[0].player.id);
      if (rows.length > 1 && perGroup >= 2) runnersUp.add(rows[1].player.id);
      for (int i = 2; i < rows.length && i < perGroup; i++) {
        extras.add(rows[i].player.id);
      }
    }

    final List<String> reversedRunners = runnersUp.reversed.toList(growable: false);
    final List<String> ordered = <String>[];
    for (int i = 0; i < winners.length; i++) {
      ordered.add(winners[i]);
      if (i < reversedRunners.length) ordered.add(reversedRunners[i]);
    }
    ordered.addAll(extras);
    return ordered.take(qualifiersCount).toList(growable: false);
  }
}

class _MutableStat {
  _MutableStat(this.player);

  final TournamentPlayerRow player;
  int played = 0;
  int wins = 0;
  int draws = 0;
  int losses = 0;
  int gf = 0;
  int ga = 0;
  int points = 0;
}
