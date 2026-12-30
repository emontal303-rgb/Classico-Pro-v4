import 'package:classico_pro/core/accounting/accounting_exception.dart';

/// Default chart of accounts matching `docs/MASTER_PLAN.md` §4.ب.
class DefaultAccountDef {
  const DefaultAccountDef({
    required this.code,
    required this.name,
    required this.accountType,
  });

  final String code;
  final String name;
  final String accountType;
}

abstract final class LedgerAccountCodes {
  // Assets
  static const String cashDrawer = '1010';
  static const String vodafoneCash = '1020';
  static const String instapay = '1030';
  static const String rawInventory = '1100';
  static const String customerReceivables = '1200';

  // Liabilities & Equity
  static const String supplierPayables = '2010';
  static const String staffPayables = '2020';
  static const String openingEquity = '3010';

  // Revenues
  static const String psRevenue = '4010';
  static const String cafeRevenue = '4020';
  static const String tournamentRevenue = '4030';

  // Expenses / COGS
  static const String cogs = '5010';
  static const String waste = '5020';
  static const String operatingExpenses = '5030';
  static const String salaries = '5040';
  static const String cashVariance = '5050';

  static const List<DefaultAccountDef> defaults = <DefaultAccountDef>[
    DefaultAccountDef(
      code: cashDrawer,
      name: 'الصندوق / الدرج',
      accountType: 'asset',
    ),
    DefaultAccountDef(
      code: vodafoneCash,
      name: 'فودافون كاش / محفظة',
      accountType: 'asset',
    ),
    DefaultAccountDef(
      code: instapay,
      name: 'إنستاباي',
      accountType: 'asset',
    ),
    DefaultAccountDef(
      code: rawInventory,
      name: 'مخزون الخامات',
      accountType: 'asset',
    ),
    DefaultAccountDef(
      code: customerReceivables,
      name: 'ذمم العملاء (الآجل)',
      accountType: 'asset',
    ),
    DefaultAccountDef(
      code: supplierPayables,
      name: 'ذمم الموردين',
      accountType: 'liability',
    ),
    DefaultAccountDef(
      code: staffPayables,
      name: 'سلف ومستحقات الموظفين',
      accountType: 'liability',
    ),
    DefaultAccountDef(
      code: openingEquity,
      name: 'أرصدة افتتاحية / رأس المال',
      accountType: 'equity',
    ),
    DefaultAccountDef(
      code: psRevenue,
      name: 'إيرادات أجهزة بلايستيشن',
      accountType: 'revenue',
    ),
    DefaultAccountDef(
      code: cafeRevenue,
      name: 'إيرادات الكافيه والصالة',
      accountType: 'revenue',
    ),
    DefaultAccountDef(
      code: tournamentRevenue,
      name: 'إيرادات البطولات',
      accountType: 'revenue',
    ),
    DefaultAccountDef(
      code: cogs,
      name: 'تكلفة البضاعة المباعة (COGS)',
      accountType: 'expense',
    ),
    DefaultAccountDef(
      code: waste,
      name: 'الهالك والتالف وفروق الجرد',
      accountType: 'expense',
    ),
    DefaultAccountDef(
      code: operatingExpenses,
      name: 'مصروفات تشغيلية',
      accountType: 'expense',
    ),
    DefaultAccountDef(
      code: salaries,
      name: 'رواتب ومكافآت',
      accountType: 'expense',
    ),
    DefaultAccountDef(
      code: cashVariance,
      name: 'عجز / زيادة الصندوق',
      accountType: 'expense',
    ),
  ];

  /// Maps a validated payment method string (`cash`, `instapay`, `wallet`)
  /// strictly to its asset ledger account code (throws on invalid input).
  static String assetAccountForPaymentMethod(String method) {
    return switch (method.trim().toLowerCase()) {
      'cash' => cashDrawer,
      'instapay' => instapay,
      'wallet' || 'vodafone_cash' => vodafoneCash,
      _ => throw AccountingException(
        'INVALID_PAYMENT_METHOD',
        'طريقة الدفع غير صالحة: $method',
      ),
    };
  }

  /// Localized Arabic label for ledger descriptions.
  static String paymentMethodLabelAr(String method) {
    return switch (method.trim().toLowerCase()) {
      'cash' => 'نقدي',
      'instapay' => 'إنستاباي',
      'wallet' || 'vodafone_cash' => 'فودافون كاش / محفظة',
      'supplier_credit' => 'آجل مورد',
      'credit' => 'آجل عميل',
      _ => method,
    };
  }
}
