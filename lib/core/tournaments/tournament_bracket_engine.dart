import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/tournaments/tournament_models.dart';
import 'package:classico_pro/core/tournaments/tournament_standings_engine.dart';
import 'package:uuid/uuid.dart';

/// Draft match emitted by [TournamentBracketEngine] before persistence.
class TournamentMatchDraft {
  TournamentMatchDraft({
    required this.id,
    required this.tenantId,
    required this.tournamentId,
    required this.stage,
    required this.roundNumber,
    required this.matchOrder,
    this.groupIndex,
    this.playerAId,
    this.playerBId,
    this.scoreA,
    this.scoreB,
    this.winnerId,
    this.isBye = false,
    this.isCompleted = false,
    this.nextMatchId,
    this.nextMatchSlot,
  });

  final String id;
  final String tenantId;
  final String tournamentId;
  final String stage;
  final int roundNumber;
  final int matchOrder;
  final int? groupIndex;
  String? playerAId;
  String? playerBId;
  int? scoreA;
  int? scoreB;
  String? winnerId;
  bool isBye;
  bool isCompleted;
  String? nextMatchId;
  String? nextMatchSlot;
}

/// Pure deterministic match generator for Cup, League (Berger Circle) &
/// Groups+Knockout. Delegates standings/bracket views to [TournamentStandingsEngine].
abstract final class TournamentBracketEngine {
  static const Uuid _uuid = Uuid();

  static int nextPowerOfTwo(int count) {
    int p = 2;
    while (p < count && p < 64) {
      p *= 2;
    }
    return p;
  }

  static List<StandingRow> computeStandings({
    required List<TournamentPlayerRow> players,
    required List<TournamentMatchRow> matches,
    int? groupIndex,
  }) => TournamentStandingsEngine.computeStandings(
    players: players,
    matches: matches,
    groupIndex: groupIndex,
  );

  static SymmetricBracketView? buildSymmetricBracket(
    List<TournamentMatchRow> allMatches,
  ) => TournamentStandingsEngine.buildSymmetricBracket(allMatches);

  static List<String> crossSeedQualifiers({
    required Map<int, List<StandingRow>> groupStandings,
    required int qualifiersCount,
  }) => TournamentStandingsEngine.crossSeedQualifiers(
    groupStandings: groupStandings,
    qualifiersCount: qualifiersCount,
  );

  static List<TournamentMatchDraft> buildKnockoutBracket({
    required String tenantId,
    required String tournamentId,
    required List<String> seededPlayerIds,
    required int bracketSizeOverride,
  }) {
    final int size = bracketSizeOverride >= 2
        ? nextPowerOfTwo(bracketSizeOverride)
        : nextPowerOfTwo(seededPlayerIds.length);
    final int totalRounds = _log2(size);
    final List<List<TournamentMatchDraft>> rounds = <List<TournamentMatchDraft>>[];

    for (int r = 1; r <= totalRounds; r++) {
      final int matchesInRound = size >> r;
      rounds.add(
        List<TournamentMatchDraft>.generate(
          matchesInRound,
          (int idx) => TournamentMatchDraft(
            id: _uuid.v4(),
            tenantId: tenantId,
            tournamentId: tournamentId,
            stage: 'knockout',
            roundNumber: r,
            matchOrder: idx + 1,
          ),
        ),
      );
    }

    for (int r = 0; r < totalRounds - 1; r++) {
      for (int i = 0; i < rounds[r].length; i++) {
        rounds[r][i].nextMatchId = rounds[r + 1][i ~/ 2].id;
        rounds[r][i].nextMatchSlot = (i % 2 == 0) ? 'a' : 'b';
      }
    }

    final List<String?> slots = List<String?>.filled(size, null);
    for (int i = 0; i < seededPlayerIds.length && i < size; i++) {
      slots[i] = seededPlayerIds[i];
    }
    final List<TournamentMatchDraft> round1 = rounds.first;
    final List<int> pairOrder = _standardSeedOrder(size);
    for (int m = 0; m < round1.length; m++) {
      round1[m].playerAId = slots[pairOrder[m * 2]];
      round1[m].playerBId = slots[pairOrder[m * 2 + 1]];
    }

    final Map<String, TournamentMatchDraft> byId = <String, TournamentMatchDraft>{
      for (final List<TournamentMatchDraft> rnd in rounds)
        for (final TournamentMatchDraft m in rnd) m.id: m,
    };

    bool changed = true;
    while (changed) {
      changed = false;
      for (final List<TournamentMatchDraft> rnd in rounds) {
        for (final TournamentMatchDraft m in rnd) {
          if (m.isCompleted) continue;
          final bool hasA = m.playerAId != null;
          final bool hasB = m.playerBId != null;
          if (m.roundNumber == 1 && hasA && !hasB) {
            _resolveBye(m, m.playerAId!, 3, 0, byId);
            changed = true;
          } else if (m.roundNumber == 1 && !hasA && hasB) {
            _resolveBye(m, m.playerBId!, 0, 3, byId);
            changed = true;
          } else if (m.roundNumber == 1 && !hasA && !hasB) {
            m.isBye = true;
            m.isCompleted = true;
            m.scoreA = 0;
            m.scoreB = 0;
            changed = true;
          } else if (m.roundNumber > 1 && (hasA ^ hasB)) {
            final List<TournamentMatchDraft> feeders = byId.values
                .where(
                  (TournamentMatchDraft c) =>
                      c.nextMatchId == m.id && c.nextMatchSlot == (hasA ? 'b' : 'a'),
                )
                .toList(growable: false);
            if (feeders.isEmpty ||
                feeders.every((TournamentMatchDraft f) => f.isCompleted && f.winnerId == null)) {
              _resolveBye(m, hasA ? m.playerAId! : m.playerBId!, hasA ? 3 : 0, hasB ? 3 : 0, byId);
              changed = true;
            }
          }
        }
      }
    }
    return rounds.expand((List<TournamentMatchDraft> r) => r).toList();
  }

  static void _resolveBye(
    TournamentMatchDraft m,
    String winnerId,
    int scoreA,
    int scoreB,
    Map<String, TournamentMatchDraft> byId,
  ) {
    m.isBye = true;
    m.isCompleted = true;
    m.winnerId = winnerId;
    m.scoreA = scoreA;
    m.scoreB = scoreB;
    if (m.nextMatchId != null && m.nextMatchSlot != null) {
      final TournamentMatchDraft? next = byId[m.nextMatchId!];
      if (next != null) {
        if (m.nextMatchSlot == 'a') {
          next.playerAId = winnerId;
        } else {
          next.playerBId = winnerId;
        }
      }
    }
  }

  static List<TournamentMatchDraft> buildRoundRobin({
    required String tenantId,
    required String tournamentId,
    required String stage,
    required List<String> playerIds,
    int? groupIndex,
  }) {
    if (playerIds.length < 2) return const <TournamentMatchDraft>[];
    final List<String?> circle = List<String?>.from(playerIds);
    if (circle.length.isOdd) circle.add(null);
    final int n = circle.length;
    final List<TournamentMatchDraft> out = <TournamentMatchDraft>[];
    int order = 1;

    for (int r = 0; r < n - 1; r++) {
      for (int i = 0; i < n ~/ 2; i++) {
        final String? a = circle[i];
        final String? b = circle[n - 1 - i];
        if (a == null || b == null) continue;
        final bool swap = r.isOdd && i == 0;
        out.add(
          TournamentMatchDraft(
            id: _uuid.v4(),
            tenantId: tenantId,
            tournamentId: tournamentId,
            stage: stage,
            groupIndex: groupIndex,
            roundNumber: r + 1,
            matchOrder: order++,
            playerAId: swap ? b : a,
            playerBId: swap ? a : b,
          ),
        );
      }
      circle.insert(1, circle.removeLast());
    }
    return out;
  }

  static Map<int, List<String>> assignSerpentineGroups({
    required List<String> playerIds,
    required int groupsCount,
    int? maxPlayersPerGroup,
  }) {
    final int gCount = groupsCount.clamp(2, 8);
    final Map<int, List<String>> groups = <int, List<String>>{
      for (int g = 0; g < gCount; g++) g: <String>[],
    };
    final int cap = maxPlayersPerGroup ?? ((playerIds.length + gCount - 1) ~/ gCount);
    for (int i = 0; i < playerIds.length; i++) {
      final int row = i ~/ gCount;
      final int col = row.isEven ? (i % gCount) : (gCount - 1 - (i % gCount));
      if (groups[col]!.length < cap) {
        groups[col]!.add(playerIds[i]);
      } else {
        for (int g = 0; g < gCount; g++) {
          if (groups[g]!.length < cap) {
            groups[g]!.add(playerIds[i]);
            break;
          }
        }
      }
    }
    return groups;
  }

  static int _log2(int n) {
    int r = 0;
    int v = n;
    while (v > 1) {
      v >>= 1;
      r++;
    }
    return r;
  }

  static List<int> _standardSeedOrder(int size) {
    List<int> order = <int>[0, 1];
    while (order.length < size) {
      final int nextSize = order.length * 2;
      final List<int> expanded = <int>[];
      for (final int seed in order) {
        expanded.add(seed);
        expanded.add(nextSize - 1 - seed);
      }
      order = expanded;
    }
    return order;
  }
}
