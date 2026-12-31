import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/transfers/transfer_models.dart';
import 'package:flutter/material.dart';

enum MobilePaymentMode { cash, instapay, wallet, credit, split }

/// Touch-first Android payment-method & split-payment control
/// (strictly inside `presentation/mobile/`, zero desktop imports).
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final (MobilePaymentMode m, String label) in const <(MobilePaymentMode, String)>[
              (MobilePaymentMode.cash, 'كاش'),
              (MobilePaymentMode.instapay, 'إنستاباي'),
              (MobilePaymentMode.wallet, 'محفظة'),
              (MobilePaymentMode.credit, 'آجل'),
              (MobilePaymentMode.split, 'مختلط'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: mode == m,
                selectedColor: tokens.accentSoft,
                onSelected: (_) => onModeChanged(m),
                labelStyle: TextStyle(
                  color: mode == m
                      ? (tokens.isDark ? tokens.accent : tokens.accentStrong)
                      : tokens.textPrimary,
                  fontWeight: mode == m ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
          ],
        ),
        if (mode == MobilePaymentMode.split) ...<Widget>[
          const SizedBox(height: 12),
          TextField(
            controller: cashController,
            onChanged: (_) => onSplitChanged(),
            textDirection: TextDirection.ltr,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'كاش (ج)'),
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
            decoration: const InputDecoration(labelText: 'محفظة (ج)'),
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
