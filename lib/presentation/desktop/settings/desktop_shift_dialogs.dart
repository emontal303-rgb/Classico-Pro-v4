import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/accounting/money_input_formatter.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/settings/journal_shift_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/presentation/desktop/settings/desktop_full_journal_dialog.dart';
import 'package:flutter/material.dart';

export 'package:classico_pro/presentation/desktop/settings/desktop_full_journal_dialog.dart';

/// Polished Z-Report Shift Close modal with channel breakdown, formatted
/// `MoneyTextInputFormatter`, and live drawer variance badge.
Future<({int countedPiasters, String notes})?> showDesktopCloseShiftDialog(
  BuildContext context,
  ShiftJournalState state,
) {
  return showDialog<({int countedPiasters, String notes})>(
    context: context,
    builder: (BuildContext _) => _DesktopCloseShiftDialog(state: state),
  );
}

class _DesktopCloseShiftDialog extends StatefulWidget {
  const _DesktopCloseShiftDialog({required this.state});
  final ShiftJournalState state;

  @override
  State<_DesktopCloseShiftDialog> createState() =>
      _DesktopCloseShiftDialogState();
}

class _DesktopCloseShiftDialogState extends State<_DesktopCloseShiftDialog> {
  late final TextEditingController _countedCtrl;
  final TextEditingController _notesCtrl = TextEditingController();
  int _countedPiasters = 0;

  @override
  void initState() {
    super.initState();
    _countedPiasters = widget.state.expectedCashPiasters;
    _countedCtrl = TextEditingController(
      text: (_countedPiasters / 100).toStringAsFixed(2),
    );
    _countedCtrl.addListener(_onCountedChanged);
  }

  void _onCountedChanged() {
    try {
      final int parsed = Money.parseEgp(_countedCtrl.text.trim()).piasters;
      if (parsed != _countedPiasters && mounted) {
        setState(() => _countedPiasters = parsed);
      }
    } on Exception {
      // Keep last valid value while typing.
    }
  }

  @override
  void dispose() {
    _countedCtrl.removeListener(_onCountedChanged);
    _countedCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    final ShiftJournalState s = widget.state;
    final int variance = _countedPiasters - s.expectedCashPiasters;
    final Color accentFg = t.isDark ? t.accent : t.accentStrong;
    final Color varColor = variance == 0
        ? t.success
        : (variance > 0 ? t.info : t.danger);
    final String varLabel = variance == 0
        ? 'مطابق تماماً'
        : (variance > 0
            ? 'زيادة بالدرج: +${Money.fromPiasters(variance).formatEgp()}'
            : 'عجز بالدرج: ${Money.fromPiasters(variance).formatEgp()}');

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Container(
          padding: const EdgeInsetsDirectional.all(22),
          decoration: BoxDecoration(
            color: t.surfaceElevated,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: t.borderStrong),
            boxShadow: <BoxShadow>[
              BoxShadow(color: t.shadowSoft, blurRadius: 28, offset: const Offset(0, 12)),
            ],
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: t.accentSoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        child: AppIcons.build(AppIcons.notebook, size: 22, color: accentFg),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'تقفيل الوردية (Z-Report)',
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (s.shiftStartUtc != null)
                            Text(
                              'بدأت الساعة ${formatShiftTime12h(s.shiftStartUtc!)} · ${s.rows.length} حركة',
                              style: TextStyle(fontSize: 12, color: t.textSecondary),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'إغلاق',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(AppIcons.close),
                    ),
                  ],
                ),
                if (s.hasOpenActivity) ...<Widget>[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsetsDirectional.all(10),
                    decoration: BoxDecoration(
                      color: t.warningSoft,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: t.warning.withValues(alpha: 0.5)),
                    ),
                    child: Row(
                      children: <Widget>[
                        AppIcons.build(AppIcons.warning, size: 17, color: t.warning),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'تنبيه: يوجد ${s.runningDevicesCount} أجهزة و${s.openLoungeCount} فواتير صالة مفتوحة حالياً.',
                            style: TextStyle(
                              fontSize: 12,
                              color: t.warning,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    ShiftBreakdownTile('الأجهزة', s.psRevenuePiasters, accentFg, t.accentSoft),
                    ShiftBreakdownTile('الصالة', s.loungeRevenuePiasters, t.info, t.infoSoft),
                    ShiftBreakdownTile('مديونية محصلة', s.creditCollectedPiasters, t.purple, t.purpleSoft),
                    ShiftBreakdownTile('المصروفات', s.expensesPiasters, t.danger, t.dangerSoft),
                    ShiftBreakdownTile('الرواتب', s.salariesPiasters, t.warning, t.warningSoft),
                    ShiftBreakdownTile('الصافي', s.netPiasters, t.success, t.successSoft),
                  ],
                ),
                const SizedBox(height: 12),
                ShiftPaymentMethodsCard(state: s),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsetsDirectional.all(14),
                  decoration: BoxDecoration(
                    color: t.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: t.borderSubtle),
                  ),
                  child: Column(
                    children: <Widget>[
                      _SummaryLine('إجمالي الداخل', s.totalInPiasters, t.success),
                      const SizedBox(height: 4),
                      _SummaryLine('إجمالي الخارج', s.totalOutPiasters, t.danger),
                      Divider(color: t.borderSubtle, height: 16),
                      _SummaryLine(
                        'النقد المتوقع بالدرج',
                        s.expectedCashPiasters,
                        accentFg,
                        bold: true,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _countedCtrl,
                  inputFormatters: const <MoneyTextInputFormatter>[
                    MoneyTextInputFormatter(),
                  ],
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: AppTypography.tabular(
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  decoration: const InputDecoration(
                    labelText: 'الجرد الفعلي للدرج (ج.م)',
                    prefixIcon: Icon(AppIcons.wallet),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsetsDirectional.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: varColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        'فرق الجرد',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: varColor),
                      ),
                      Text(
                        varLabel,
                        style: AppTypography.tabular(
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: varColor),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _notesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'ملاحظات التقفيل (اختياري)',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('إلغاء'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                        onPressed: () => Navigator.of(context).pop((
                          countedPiasters: _countedPiasters,
                          notes: _notesCtrl.text,
                        )),
                        icon: AppIcons.build(AppIcons.check, size: 18, color: t.onAccent),
                        label: const Text('تأكيد تقفيل الوردية'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine(this.label, this.piasters, this.color, {this.bold = false});
  final String label;
  final int piasters;
  final Color color;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        Text(
          label,
          style: TextStyle(
            fontSize: bold ? 14 : 12.5,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Text(
            Money.fromPiasters(piasters).formatEgp(),
            style: AppTypography.tabular(
              TextStyle(
                fontSize: bold ? 15.5 : 13,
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
