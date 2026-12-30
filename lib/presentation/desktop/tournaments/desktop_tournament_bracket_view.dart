import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/icons/brand_assets.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/tournaments/tournament_models.dart';
import 'package:flutter/material.dart';

/// Displays Symmetric Bracket (`leftRounds` + center Final + `rightRounds`),
/// League Standings (Berger), or Groups + Advance-to-Knockout panels.
class DesktopTournamentBracketView extends StatelessWidget {
  const DesktopTournamentBracketView({
    super.key,
    required this.detail,
    required this.onRecordMatch,
    required this.onAdvanceToKnockout,
  });

  final TournamentDetailVm detail;
  final void Function(TournamentMatchRow match) onRecordMatch;
  final VoidCallback onAdvanceToKnockout;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    final Map<String, TournamentPlayerRow> byId = detail.playersById;

    return SingleChildScrollView(
      padding: const EdgeInsetsDirectional.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (detail.mode == TournamentMode.league) ...<Widget>[
            _StandingsTable(title: 'جدول ترتيب الدوري (نقاط → فارق → أهداف → مواجهات)', rows: detail.leagueStandings),
            const SizedBox(height: 16),
            _FixturesWrap(
              title: 'مباريات الدوري',
              matches: detail.matches.where((TournamentMatchRow m) => m.stage == 'league').toList(),
              byId: byId,
              onTap: onRecordMatch,
            ),
          ],
          if (detail.mode == TournamentMode.groupsKnockout) ...<Widget>[
            if (detail.allGroupMatchesCompleted && !detail.hasKnockoutMatches)
              Padding(
                padding: const EdgeInsetsDirectional.only(bottom: 12),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FilledButton.icon(
                    onPressed: onAdvanceToKnockout,
                    icon: AppIcons.build(AppIcons.trophy, size: 18, color: t.onAccent),
                    label: const Text('تصعيد المتأهلين للأدوار الإقصائية الآن'),
                  ),
                ),
              ),
            for (final MapEntry<int, List<StandingRow>> e in detail.groupStandings.entries) ...<Widget>[
              _StandingsTable(title: 'المجموعة ${e.key + 1}', rows: e.value),
              const SizedBox(height: 8),
              _FixturesWrap(
                title: 'مباريات المجموعة ${e.key + 1}',
                matches: detail.matches
                    .where((TournamentMatchRow m) => m.stage == 'group' && m.groupIndex == e.key)
                    .toList(),
                byId: byId,
                onTap: onRecordMatch,
              ),
              const SizedBox(height: 14),
            ],
          ],
          if (detail.symmetricBracket != null) ...<Widget>[
            Text(
              'شجرة الأدوار الإقصائية المتماثلة',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    for (final List<TournamentMatchRow> rnd in detail.symmetricBracket!.leftRounds)
                      _BracketColumn(matches: rnd, byId: byId, onTap: onRecordMatch),
                    if (detail.symmetricBracket!.finalMatch != null)
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 12),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: t.warningSoft,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: t.warning, width: 1.5),
                        ),
                        child: Column(
                          children: <Widget>[
                            AppIcons.build(AppIcons.trophy, size: 28, color: t.warning),
                            const SizedBox(height: 4),
                            Text('النهائي', style: TextStyle(color: t.warning, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 6),
                            _MatchCard(
                              match: detail.symmetricBracket!.finalMatch!,
                              byId: byId,
                              onTap: onRecordMatch,
                            ),
                          ],
                        ),
                      ),
                    for (final List<TournamentMatchRow> rnd in detail.symmetricBracket!.rightRounds)
                      _BracketColumn(matches: rnd, byId: byId, onTap: onRecordMatch),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BracketColumn extends StatelessWidget {
  const _BracketColumn({required this.matches, required this.byId, required this.onTap});

  final List<TournamentMatchRow> matches;
  final Map<String, TournamentPlayerRow> byId;
  final void Function(TournamentMatchRow) onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: matches
            .map(
              (TournamentMatchRow m) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: _MatchCard(match: m, byId: byId, onTap: onTap),
              ),
            )
            .toList(growable: false),
      ),
    );
  }
}

class _MatchCard extends StatelessWidget {
  const _MatchCard({required this.match, required this.byId, required this.onTap});

  final TournamentMatchRow match;
  final Map<String, TournamentPlayerRow> byId;
  final void Function(TournamentMatchRow) onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    final TournamentPlayerRow? a = match.playerAId != null ? byId[match.playerAId!] : null;
    final TournamentPlayerRow? b = match.playerBId != null ? byId[match.playerBId!] : null;
    final bool canEdit = !match.isBye && a != null && b != null;

    final String nameA = a?.nickname ?? (match.isBye ? 'BYE' : 'بانتظار');
    final String nameB = b?.nickname ?? (match.isBye ? 'BYE' : 'بانتظار');
    final String semanticText =
        '$nameA ${match.scoreA ?? 'لم تُلعب'} مقابل $nameB ${match.scoreB ?? 'لم تُلعب'}'
        '${match.refereeName.isNotEmpty ? ' · حكم: ${match.refereeName}' : ''}';

    return Semantics(
      button: canEdit,
      label: semanticText,
      hint: canEdit ? 'انقر لتسجيل أو تعديل النتيجة والحكم' : null,
      child: Tooltip(
        message: canEdit ? 'تسجيل / تعديل نتيجة $nameA ضد $nameB' : semanticText,
        child: InkWell(
          onTap: canEdit ? () => onTap(match) : null,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: 190,
            padding: const EdgeInsetsDirectional.all(8),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: match.isCompleted ? t.success.withValues(alpha: 0.6) : t.borderSubtle,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _playerRow(t, a, match.scoreA, match.winnerId == match.playerAId && match.isCompleted),
                Divider(height: 8, color: t.borderSubtle),
                _playerRow(t, b, match.scoreB, match.winnerId == match.playerBId && match.isCompleted),
                if (match.refereeName.isNotEmpty)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(top: 4),
                    child: Text(
                      'حكم: ${match.refereeName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, color: t.textMuted),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _playerRow(AppTokens t, TournamentPlayerRow? p, int? score, bool isWinner) {
    return Row(
      children: <Widget>[
        if (p != null)
          ExcludeSemantics(
            child: BrandAssets.svgAsset(BrandAssets.curatedLogoPath(p.logoId), size: 16),
          )
        else
          AppIcons.build(AppIcons.user, size: 14, color: t.textMuted),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            p?.nickname ?? (match.isBye ? 'BYE' : 'بانتظار...'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isWinner ? FontWeight.w800 : FontWeight.w500,
              color: isWinner ? t.success : t.textPrimary,
            ),
          ),
        ),
        if (isWinner) ...<Widget>[
          AppIcons.build(AppIcons.check, size: 12, color: t.success, semanticLabel: 'فائز'),
          const SizedBox(width: 3),
        ],
        Text(
          score?.toString() ?? '–',
          style: AppTypography.tabular(
            TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: isWinner ? t.success : t.textSecondary),
          ),
        ),
      ],
    );
  }
}

class _FixturesWrap extends StatelessWidget {
  const _FixturesWrap({
    required this.title,
    required this.matches,
    required this.byId,
    required this.onTap,
  });

  final String title;
  final List<TournamentMatchRow> matches;
  final Map<String, TournamentPlayerRow> byId;
  final void Function(TournamentMatchRow) onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(title, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: matches
              .map((TournamentMatchRow m) => _MatchCard(match: m, byId: byId, onTap: onTap))
              .toList(growable: false),
        ),
      ],
    );
  }
}

class _StandingsTable extends StatelessWidget {
  const _StandingsTable({required this.title, required this.rows});

  final String title;
  final List<StandingRow> rows;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: t.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: t.surfaceHeader,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
            ),
            child: Text(title, style: Theme.of(context).textTheme.titleSmall),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columnSpacing: 16,
              dataRowMinHeight: 36,
              dataRowMaxHeight: double.infinity,
              columns: const <DataColumn>[
                DataColumn(label: Text('#')),
                DataColumn(label: Text('اللاعب')),
                DataColumn(label: Text('لعب')),
                DataColumn(label: Tooltip(message: 'فوز', child: Text('ف'))),
                DataColumn(label: Tooltip(message: 'تعادل', child: Text('ت'))),
                DataColumn(label: Tooltip(message: 'خسارة', child: Text('خ'))),
                DataColumn(label: Text('له')),
                DataColumn(label: Text('عليه')),
                DataColumn(label: Text('فارق')),
                DataColumn(label: Text('نقاط')),
              ],
              rows: <DataRow>[
                for (int i = 0; i < rows.length; i++)
                  DataRow(
                    cells: <DataCell>[
                      DataCell(Text('${i + 1}')),
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            ExcludeSemantics(
                              child: BrandAssets.svgAsset(
                                BrandAssets.curatedLogoPath(rows[i].player.logoId),
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(rows[i].player.nickname),
                          ],
                        ),
                      ),
                      DataCell(Text('${rows[i].played}')),
                      DataCell(Text('${rows[i].wins}')),
                      DataCell(Text('${rows[i].draws}')),
                      DataCell(Text('${rows[i].losses}')),
                      DataCell(Text('${rows[i].goalsFor}')),
                      DataCell(Text('${rows[i].goalsAgainst}')),
                      DataCell(Text('${rows[i].goalDiff}')),
                      DataCell(
                        Text(
                          '${rows[i].points}',
                          style: TextStyle(
                            color: t.isDark ? t.accent : t.accentStrong,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
