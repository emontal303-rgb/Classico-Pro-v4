import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/transfers/transfer_models.dart';
import 'package:flutter/material.dart';

enum MobilePaymentMode { cash, instapay, wallet, credit, split }

/// Touch-first Android payment-method & split-payment control
/// (strictly inside `presentation/mobile/`, zero desktop imports).
///
/// Layout: Row 1 has 4 side-by-side buttons (`نقدي`, `إنستاباي`, `محفظة كاش`,
/// `مختلط` in distinct purple), and Row 2 has a full-width red `آجل` button
/// (all `>= 48dp` touch targets).
class MobilePaymentSplitFields extends StatelessWidget {
  const MobilePaymentSplitFields({
    super.key,
    required this.totalPiasters,
    required this.mode,
    required this.onModeChanged,
    required this.customers,
    required this.selectedCustomerId,
    required this.onCustomerChanged,
    required this.cashController,
    required this.instapayController,
    required this.walletController,
    required this.creditController,
    required this.onSplitChanged,
  });

  final int totalPiasters;
  final MobilePaymentMode mode;
  final ValueChanged<MobilePaymentMode> onModeChanged;
  final List<CustomerRow> customers;
  final String? selectedCustomerId;
  final ValueChanged<String?> onCustomerChanged;
  final TextEditingController cashController;
  final TextEditingController instapayController;
  final TextEditingController walletController;
  final TextEditingController creditController;
  final VoidCallback onSplitChanged;

  static PaymentSplit? tryBuildSplit({
    required MobilePaymentMode mode,
    required int totalPiasters,
    required TextEditingController cashController,
    required TextEditingController instapayController,
    required TextEditingController walletController,
    required TextEditingController creditController,
  }) {
    if (mode == MobilePaymentMode.cash) return PaymentSplit.cash(totalPiasters);
    if (mode == MobilePaymentMode.instapay) {
      return PaymentSplit.instapay(totalPiasters);
    }
    if (mode == MobilePaymentMode.wallet) {
      return PaymentSplit.wallet(totalPiasters);
    }
    if (mode == MobilePaymentMode.credit) {
      return PaymentSplit.credit(totalPiasters);
    }
    try {
      int parse(TextEditingController c) =>
          c.text.trim().isEmpty ? 0 : Money.parseEgp(c.text).piasters;
      return PaymentSplit(
        cashPiasters: parse(cashController),
        instapayPiasters: parse(instapayController),
        walletPiasters: parse(walletController),
        creditPiasters: parse(creditController),
      );
    } on Exception {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final PaymentSplit? currentSplit = tryBuildSplit(
      mode: mode,
      totalPiasters: totalPiasters,
      cashController: cashController,
      instapayController: instapayController,
      walletController: walletController,
      creditController: creditController,
    );
    final bool needsCustomer =
        mode == MobilePaymentMode.credit ||
        (mode == MobilePaymentMode.split &&
            (currentSplit?.creditPiasters ?? 0) > 0);
    final int diff = currentSplit == null
        ? totalPiasters
        : totalPiasters - currentSplit.totalPiasters;
    final Color accentFg = tokens.isDark ? tokens.accent : tokens.accentStrong;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: _MobilePaymentBtn(
                label: 'نقدي',
                icon: AppIcons.money,
                selected: mode == MobilePaymentMode.cash,
                activeFg: accentFg,
                activeBg: tokens.accentSoft,
                activeBorder: tokens.accent,
                onTap: () => onModeChanged(MobilePaymentMode.cash),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _MobilePaymentBtn(
                label: 'إنستاباي',
                icon: AppIcons.bank,
                selected: mode == MobilePaymentMode.instapay,
                activeFg: accentFg,
                activeBg: tokens.accentSoft,
                activeBorder: tokens.accent,
                onTap: () => onModeChanged(MobilePaymentMode.instapay),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _MobilePaymentBtn(
                label: 'محفظة كاش',
                icon: AppIcons.wallet,
                selected: mode == MobilePaymentMode.wallet,
                activeFg: accentFg,
                activeBg: tokens.accentSoft,
                activeBorder: tokens.accent,
                onTap: () => onModeChanged(MobilePaymentMode.wallet),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _MobilePaymentBtn(
                label: 'مختلط',
                icon: AppIcons.sliders,
                selected: mode == MobilePaymentMode.split,
                activeFg: tokens.purple,
                activeBg: tokens.purpleSoft,
                activeBorder: tokens.purple,
                tintedWhenIdle: true,
                onTap: () => onModeChanged(MobilePaymentMode.split),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _MobilePaymentBtn(
          label: 'آجل (على حساب عميل)',
          icon: AppIcons.creditCard,
          selected: mode == MobilePaymentMode.credit,
          activeFg: tokens.danger,
          activeBg: tokens.dangerSoft,
          activeBorder: tokens.danger,
          tintedWhenIdle: true,
          fullWidth: true,
          onTap: () => onModeChanged(MobilePaymentMode.credit),
        ),
        if (mode == MobilePaymentMode.split) ...<Widget>[
          const SizedBox(height: 12),
          TextField(
            controller: cashController,
            onChanged: (_) => onSplitChanged(),
            textDirection: TextDirection.ltr,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'نقدي (ج)'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: instapayController,
            onChanged: (_) => onSplitChanged(),
            textDirection: TextDirection.ltr,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'إنستاباي (ج)'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: walletController,
            onChanged: (_) => onSplitChanged(),
            textDirection: TextDirection.ltr,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'محفظة كاش (ج)'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: creditController,
            onChanged: (_) => onSplitChanged(),
            textDirection: TextDirection.ltr,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'آجل (ج)'),
          ),
          const SizedBox(height: 8),
          Text(
            diff == 0
                ? 'المجموع مطابق للإجمالي ✓'
                : 'المتبقي للتوزيع: ${Money.fromPiasters(diff).formatEgp()}',
            style: AppTypography.tabular(
              Theme.of(context).textTheme.labelMedium ??
                  const TextStyle(fontSize: 13),
            ).copyWith(color: diff == 0 ? tokens.success : tokens.danger),
          ),
        ],
        if (needsCustomer) ...<Widget>[
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: selectedCustomerId,
            decoration: const InputDecoration(labelText: 'حساب العميل الآجل'),
            items: customers
                .map(
                  (CustomerRow c) => DropdownMenuItem<String>(
                    value: c.id,
                    child: Text(
                      '${c.name} (${Money.fromPiasters(c.balancePiasters).formatEgp()})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(growable: false),
            onChanged: onCustomerChanged,
          ),
        ],
      ],
    );
  }
}

class _MobilePaymentBtn extends StatelessWidget {
  const _MobilePaymentBtn({
    required this.label,
    required this.icon,
    required this.selected,
    required this.activeFg,
    required this.activeBg,
    required this.activeBorder,
    required this.onTap,
    this.tintedWhenIdle = false,
    this.fullWidth = false,
  });

  final String label;
  final AppIcon icon;
  final bool selected;
  final Color activeFg;
  final Color activeBg;
  final Color activeBorder;
  final VoidCallback onTap;
  final bool tintedWhenIdle;
  final bool fullWidth;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final Color bg = selected
        ? activeBg
        : (tintedWhenIdle ? activeBg.withValues(alpha: 0.45) : tokens.surface);
    final Color border = selected
        ? activeBorder
        : (tintedWhenIdle ? activeBorder.withValues(alpha: 0.45) : tokens.borderSubtle);
    final Color fg = selected
        ? activeFg
        : (tintedWhenIdle ? activeFg : tokens.textPrimary);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          height: fullWidth ? 48 : 54,
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border, width: selected ? 1.8 : 1),
          ),
          child: fullWidth
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    AppIcons.build(icon, size: 18, color: fg),
                    const SizedBox(width: 8),
                    Text(
                      label,
                      style: TextStyle(
                        color: fg,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    if (selected) ...<Widget>[
                      const SizedBox(width: 6),
                      AppIcons.build(AppIcons.check, size: 16, color: fg),
                    ],
                  ],
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    AppIcons.build(icon, size: 18, color: fg),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: TextStyle(
                          color: fg,
                          fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}