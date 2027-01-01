import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/transfers/transfer_models.dart';
import 'package:flutter/material.dart';

enum PaymentModeOption { cash, instapay, wallet, credit, split }

/// Reusable Windows Desktop payment-method & split-payment control
/// (strictly inside `presentation/desktop/`).
///
/// Layout: Row 1 has 4 equal-width buttons (`نقدي`, `إنستاباي`, `محفظة كاش`,
/// `مختلط` in distinct purple), and Row 2 has a full-width red `آجل` button.
class DesktopPaymentSplitFields extends StatelessWidget {
  const DesktopPaymentSplitFields({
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
  final PaymentModeOption mode;
  final ValueChanged<PaymentModeOption> onModeChanged;
  final List<CustomerRow> customers;
  final String? selectedCustomerId;
  final ValueChanged<String?> onCustomerChanged;
  final TextEditingController cashController;
  final TextEditingController instapayController;
  final TextEditingController walletController;
  final TextEditingController creditController;
  final VoidCallback onSplitChanged;

  static PaymentSplit? tryBuildSplit({
    required PaymentModeOption mode,
    required int totalPiasters,
    required TextEditingController cashController,
    required TextEditingController instapayController,
    required TextEditingController walletController,
    required TextEditingController creditController,
  }) {
    if (mode == PaymentModeOption.cash) {
      return PaymentSplit.cash(totalPiasters);
    }
    if (mode == PaymentModeOption.instapay) {
      return PaymentSplit.instapay(totalPiasters);
    }
    if (mode == PaymentModeOption.wallet) {
      return PaymentSplit.wallet(totalPiasters);
    }
    if (mode == PaymentModeOption.credit) {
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
        mode == PaymentModeOption.credit ||
        (mode == PaymentModeOption.split &&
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
              child: _PaymentMethodButton(
                label: 'نقدي',
                icon: AppIcons.money,
                selected: mode == PaymentModeOption.cash,
                activeFg: accentFg,
                activeBg: tokens.accentSoft,
                activeBorder: tokens.accent,
                onTap: () => onModeChanged(PaymentModeOption.cash),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _PaymentMethodButton(
                label: 'إنستاباي',
                icon: AppIcons.bank,
                selected: mode == PaymentModeOption.instapay,
                activeFg: accentFg,
                activeBg: tokens.accentSoft,
                activeBorder: tokens.accent,
                onTap: () => onModeChanged(PaymentModeOption.instapay),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _PaymentMethodButton(
                label: 'محفظة كاش',
                icon: AppIcons.wallet,
                selected: mode == PaymentModeOption.wallet,
                activeFg: accentFg,
                activeBg: tokens.accentSoft,
                activeBorder: tokens.accent,
                onTap: () => onModeChanged(PaymentModeOption.wallet),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _PaymentMethodButton(
                label: 'مختلط',
                icon: AppIcons.sliders,
                selected: mode == PaymentModeOption.split,
                activeFg: tokens.purple,
                activeBg: tokens.purpleSoft,
                activeBorder: tokens.purple,
                tintedWhenIdle: true,
                onTap: () => onModeChanged(PaymentModeOption.split),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _PaymentMethodButton(
          label: 'آجل (على حساب عميل)',
          icon: AppIcons.creditCard,
          selected: mode == PaymentModeOption.credit,
          activeFg: tokens.danger,
          activeBg: tokens.dangerSoft,
          activeBorder: tokens.danger,
          tintedWhenIdle: true,
          fullWidth: true,
          onTap: () => onModeChanged(PaymentModeOption.credit),
        ),
        if (mode == PaymentModeOption.split) ...<Widget>[
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: _MoneyField(
                  label: 'نقدي (ج)',
                  controller: cashController,
                  onChanged: (_) => onSplitChanged(),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MoneyField(
                  label: 'إنستاباي (ج)',
                  controller: instapayController,
                  onChanged: (_) => onSplitChanged(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: _MoneyField(
                  label: 'محفظة كاش (ج)',
                  controller: walletController,
                  onChanged: (_) => onSplitChanged(),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MoneyField(
                  label: 'آجل (ج)',
                  controller: creditController,
                  onChanged: (_) => onSplitChanged(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            diff == 0
                ? 'المجموع مطابق للإجمالي ✓'
                : 'المتبقي للتوزيع: ${Money.fromPiasters(diff).formatEgp()}',
            style: AppTypography.tabular(
              Theme.of(context).textTheme.labelMedium ??
                  const TextStyle(fontSize: 12),
            ).copyWith(color: diff == 0 ? tokens.success : tokens.danger),
          ),
        ],
        if (needsCustomer) ...<Widget>[
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: selectedCustomerId,
            decoration: const InputDecoration(
              labelText: 'حساب العميل الآجل',
              isDense: true,
            ),
            items: customers
                .map(
                  (CustomerRow c) => DropdownMenuItem<String>(
                    value: c.id,
                    child: Text(
                      '${c.name} (رصيد: ${Money.fromPiasters(c.balancePiasters).formatEgp()})',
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

class _PaymentMethodButton extends StatelessWidget {
  const _PaymentMethodButton({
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
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          height: fullWidth ? 40 : 42,
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: border, width: selected ? 1.6 : 1),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              AppIcons.build(icon, size: 16, color: fg),
              const SizedBox(width: 6),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      color: fg,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
                      fontSize: fullWidth ? 13 : 12.5,
                    ),
                  ),
                ),
              ),
              if (selected) ...<Widget>[
                const SizedBox(width: 4),
                AppIcons.build(AppIcons.check, size: 14, color: fg),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MoneyField extends StatelessWidget {
  const _MoneyField({
    required this.label,
    required this.controller,
    required this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textDirection: TextDirection.ltr,
      style: AppTypography.tabular(
        Theme.of(context).textTheme.bodyMedium ?? const TextStyle(fontSize: 13),
      ),
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
      ),
    );
  }
}