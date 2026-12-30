import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/transfers/transfer_models.dart';
import 'package:flutter/material.dart';

enum PaymentModeOption { cash, instapay, wallet, credit, split }

/// Reusable Windows Desktop payment-method & split-payment control
/// (strictly inside `presentation/desktop/`).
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: <Widget>[
            _ModeChip(
              label: 'كاش',
              selected: mode == PaymentModeOption.cash,
              onTap: () => onModeChanged(PaymentModeOption.cash),
            ),
            _ModeChip(
              label: 'إنستاباي',
              selected: mode == PaymentModeOption.instapay,
              onTap: () => onModeChanged(PaymentModeOption.instapay),
            ),
            _ModeChip(
              label: 'محفظة',
              selected: mode == PaymentModeOption.wallet,
              onTap: () => onModeChanged(PaymentModeOption.wallet),
            ),
            _ModeChip(
              label: 'آجل',
              selected: mode == PaymentModeOption.credit,
              onTap: () => onModeChanged(PaymentModeOption.credit),
            ),
            _ModeChip(
              label: 'دفع مختلط',
              selected: mode == PaymentModeOption.split,
              onTap: () => onModeChanged(PaymentModeOption.split),
            ),
          ],
        ),
        if (mode == PaymentModeOption.split) ...<Widget>[
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: _MoneyField(
                  label: 'كاش (ج)',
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
                  label: 'محفظة (ج)',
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

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: tokens.accentSoft,
      labelStyle: TextStyle(
        color: selected ? tokens.accent : tokens.textPrimary,
        fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
        fontSize: 12,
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
