import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/settings/journal_shift_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/presentation/desktop/common/desktop_data_grid.dart';
import 'package:flutter/material.dart';

String formatShiftTime12h(DateTime utc) {
  final DateTime l = utc.toLocal();
  final int h12 = l.hour % 12 == 0 ? 12 : l.hour % 12;
  final String mm = l.minute.toString().padLeft(2, '0');
  final String p = l.hour < 12 ? 'ص' : 'م';
  return '$h12:$mm $p';
}

/// Polished Daily Journal modal with KPI strip, 12-hour timestamps & live search.
Future<void> showDesktopFullJournalDialog(
  BuildContext context,
  ShiftJournalState state,
) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext _) => _DesktopFullJournalDialog(state: state),
  );
}

class _DesktopFullJournalDialog extends StatefulWidget {
  const _DesktopFullJournalDialog({required this.state});
  final ShiftJournalState state;

  @override
  State<_DesktopFullJournalDialog> createState() =>
      _DesktopFullJournalDialogState();
}

class _DesktopFullJournalDialogState extends State<_DesktopFullJournalDialog> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    final ShiftJournalState s = widget.state;
    final String q = _search.trim().toLowerCase();
    final List<JournalDetailRowVm> filtered = q.isEmpty
        ? s.rows
        : s.rows
            .where(
              (r) =>
                  r.memo.toLowerCase().contains(q) ||
                  r.kindLabel.toLowerCase().contains(q) ||
                  r.actorName.toLowerCase().contains(q),
            )
            .toList(growable: false);

    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: SizedBox(
        width: 960,
        height: 600,
        child: Padding(
          padding: const EdgeInsetsDirectional.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  AppIcons.build(AppIcons.notebook, size: 22, color: t.accent),
                  const SizedBox(width: 8),
                  Text(
                    'كشف اليومية التفصيلي',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  SizedBox(
                    width: 240,
                    child: TextField(
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'بحث في البيان أو القسم...',
                        prefixIcon: AppIcons.build(AppIcons.search, size: 17),
                      ),
                      onChanged: (String v) => setState(() => _search = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'إغلاق',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(AppIcons.close),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  ShiftBreakdownTile('الداخل', s.totalInPiasters, t.success, t.successSoft),
                  ShiftBreakdownTile('الخارج', s.totalOutPiasters, t.danger, t.dangerSoft),
                  ShiftBreakdownTile('الصافي', s.netPiasters, t.isDark ? t.accent : t.accentStrong, t.accentSoft),
                  ShiftBreakdownTile('المتوقع بالدرج', s.expectedCashPiasters, t.info, t.infoSoft),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: DesktopDataGrid(
                  minWidth: 740,
                  columns: const <DesktopGridColumn>[
                    DesktopGridColumn(label: 'الوقت', fixedWidth: 92),
                    DesktopGridColumn(label: 'القسم', fixedWidth: 125),
                    DesktopGridColumn(label: 'البيان', flex: 2),
                    DesktopGridColumn(label: 'الفرع', fixedWidth: 100),
                    DesktopGridColumn(label: 'المسؤول', fixedWidth: 115),
                    DesktopGridColumn(label: 'المبلغ', fixedWidth: 115, alignment: AlignmentDirectional.centerEnd),
                  ],
                  rows: filtered
                      .map(
                        (JournalDetailRowVm r) => DesktopGridRow(
                          cells: <Widget>[
                            Text(
                              formatShiftTime12h(r.postedAtUtc),
                              style: AppTypography.tabular(const TextStyle(fontSize: 12)),
                            ),
                            Text(r.kindLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
                            Text(r.memo, maxLines: 1, overflow: TextOverflow.ellipsis),
                            Text(r.branchName, maxLines: 1, overflow: TextOverflow.ellipsis),
                            Text(r.actorName, maxLines: 1, overflow: TextOverflow.ellipsis),
                            Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                Money.fromPiasters(r.entryAmountPiasters).formatEgp(),
                                style: AppTypography.tabular(
                                  TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: r.isInflow ? t.success : t.danger,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                      .toList(growable: false),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ShiftBreakdownTile extends StatelessWidget {
  const ShiftBreakdownTile(this.label, this.piasters, this.color, this.bg, {super.key});
  final String label;
  final int piasters;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 150,
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(label, style: TextStyle(fontSize: 11.5, color: color, fontWeight: FontWeight.w600)),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              Money.fromPiasters(piasters).formatEgp(),
              style: AppTypography.tabular(
                TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: color),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Payment-method breakdown card shown during Z-Report closing so the cashier
/// can immediately verify Cash, InstaPay, Wallet Cash, Credit & Total collected.
class ShiftPaymentMethodsCard extends StatelessWidget {
  const ShiftPaymentMethodsCard({super.key, required this.state});
  final ShiftJournalState state;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    final Color accentFg = t.isDark ? t.accent : t.accentStrong;
    return Container(
      padding: const EdgeInsetsDirectional.all(12),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: t.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'الحالة المالية حسب طرق الدفع',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: t.textPrimary),
          ),
          const SizedBox(height: 8),
          _MethodLine(AppIcons.money, 'نقدي (الدرج)', state.expectedCashPiasters, accentFg),
          const SizedBox(height: 5),
          _MethodLine(AppIcons.bank, 'إنستاباي', state.instapayNetPiasters, t.info),
          const SizedBox(height: 5),
          _MethodLine(AppIcons.wallet, 'محفظة كاش', state.walletNetPiasters, t.purple),
          if (state.creditIssuedPiasters > 0) ...<Widget>[
            const SizedBox(height: 5),
            _MethodLine(AppIcons.creditCard, 'آجل مسجّل', state.creditIssuedPiasters, t.danger),
          ],
          Divider(color: t.borderSubtle, height: 14),
          _MethodLine(
            AppIcons.coins,
            'إجمالي المحصّل (كل الطرق)',
            state.totalLiquidNetPiasters,
            t.success,
            bold: true,
          ),
        ],
      ),
    );
  }
}

class _MethodLine extends StatelessWidget {
  const _MethodLine(this.icon, this.label, this.piasters, this.color, {this.bold = false});
  final AppIcon icon;
  final String label;
  final int piasters;
  final Color color;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        AppIcons.build(icon, size: 16, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: bold ? 13 : 12.2,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Text(
            Money.fromPiasters(piasters).formatEgp(),
            style: AppTypography.tabular(
              TextStyle(
                fontSize: bold ? 14 : 12.8,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
