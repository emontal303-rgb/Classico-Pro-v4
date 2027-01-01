import 'dart:async';

import 'package:classico_pro/core/accounting/business_clock.dart';
import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/catalog/expense_category_catalog.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/expenses_controller.dart';
import 'package:classico_pro/core/printing/bw_pdf_builder.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/queued_dialog_service.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MobileExpensesView extends ConsumerStatefulWidget {
  const MobileExpensesView({super.key});

  @override
  ConsumerState<MobileExpensesView> createState() => _MobileExpensesViewState();
}

class _MobileExpensesViewState extends ConsumerState<MobileExpensesView> {
  String _search = '';

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() => ref.read(expensesProvider.notifier).refresh());
  }

  Future<void> _showAddSheet() async {
    final TextEditingController amountCtrl = TextEditingController();
    final TextEditingController notesCtrl = TextEditingController();
    String category = 'goods';
    String method = 'cash';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext _, StateSetter setLocal) => SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              16,
              16,
              16,
              16 + MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text('تسجيل مصروف جديد', style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'الفئة'),
                  items: ExpenseCategoryCatalog.categories
                      .map((ExpenseCategoryDef c) {
                        final (Color fg, _) =
                            ExpenseCategoryCatalog.badgeColors(AppTokens.of(ctx), c.key);
                        return DropdownMenuItem<String>(
                          value: c.key,
                          child: Row(
                            children: <Widget>[
                              AppIcons.build(c.icon, size: 17, color: fg),
                              const SizedBox(width: 8),
                              Text(c.label),
                            ],
                          ),
                        );
                      })
                      .toList(growable: false),
                  onChanged: (v) {
                    if (v != null) setLocal(() => category = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amountCtrl,
                  textDirection: TextDirection.ltr,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'المبلغ (ج)'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: method,
                  decoration: const InputDecoration(labelText: 'الصرف من'),
                  items: const <DropdownMenuItem<String>>[
                    DropdownMenuItem<String>(value: 'cash', child: Text('نقدي')),
                    DropdownMenuItem<String>(value: 'instapay', child: Text('إنستاباي')),
                    DropdownMenuItem<String>(value: 'wallet', child: Text('محفظة كاش')),
                  ],
                  onChanged: (v) {
                    if (v != null) setLocal(() => method = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(labelText: 'ملاحظات / البيان'),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: () async {
                    try {
                      await ref.read(expensesProvider.notifier).addExpense(
                        category: category,
                        amountPiasters: Money.parseEgp(amountCtrl.text).piasters,
                        paymentMethod: method,
                        notes: notesCtrl.text,
                      );
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    } on Exception catch (e) {
                      ref.read(toastProvider.notifier).error('$e');
                    }
                  },
                  child: const Text('حفظ المصروف'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    amountCtrl.dispose();
    notesCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final MobileDesignSystem ms = MobileDesignSystem.of(context);
    final ExpensesState st = ref.watch(expensesProvider);
    final StaffSession? staff = ref.watch(activeStaffSessionProvider);
    final List<ExpenseRow> filtered = st.expenses
        .where((e) {
          if (_search.isEmpty) return true;
          final ExpenseCategoryDef cat =
              ExpenseCategoryCatalog.resolveForExpense(e.category, e.notes);
          final String noteText = ExpenseCategoryCatalog.displayNotes(e.notes);
          return cat.label.toLowerCase().contains(_search) ||
              noteText.toLowerCase().contains(_search);
        })
        .toList(growable: false);

    return RefreshIndicator(
      onRefresh: () => ref.read(expensesProvider.notifier).refresh(),
      child: ListView(
        padding: EdgeInsetsDirectional.all(ms.screenPadding),
        children: <Widget>[
          Container(
            padding: EdgeInsetsDirectional.all(ms.cardPadding),
            decoration: BoxDecoration(
              color: tokens.dangerSoft,
              borderRadius: BorderRadius.circular(ms.cardRadius),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'إجمالي المصروفات',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    Money.fromPiasters(
                      st.totalActivePiasters(filtered),
                    ).formatEgp(),
                    style: TextStyle(
                      color: tokens.danger,
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  onChanged: (v) => setState(() => _search = v.trim().toLowerCase()),
                  decoration: const InputDecoration(
                    hintText: 'بحث في المصروفات...',
                    isDense: true,
                    prefixIcon: Icon(AppIcons.search, size: 18),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: ms.minTouchTarget,
                child: FilledButton.icon(
                  onPressed: () => unawaited(_showAddSheet()),
                  icon: AppIcons.build(AppIcons.add, size: 18, color: tokens.onAccent),
                  label: const Text('مصروف'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final ExpenseRow e in filtered)
            Builder(
              builder: (BuildContext _) {
                final ExpenseCategoryDef cat =
                    ExpenseCategoryCatalog.resolveForExpense(e.category, e.notes);
                final String cleanNotes = ExpenseCategoryCatalog.displayNotes(e.notes);
                final (Color fg, Color bg) =
                    ExpenseCategoryCatalog.badgeColors(tokens, cat.key);
                return Padding(
                  padding: const EdgeInsetsDirectional.only(bottom: 8),
                  child: Container(
                    padding: EdgeInsetsDirectional.all(ms.cardPadding - 2),
                    decoration: BoxDecoration(
                      color: tokens.surface,
                      borderRadius: BorderRadius.circular(ms.cardRadius),
                      border: Border.all(color: tokens.borderSubtle),
                    ),
                    child: Row(
                      children: <Widget>[
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: bg,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Center(
                            child: AppIcons.build(cat.icon, size: 20, color: fg),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                cat.label,
                                style: const TextStyle(fontWeight: FontWeight.w800),
                              ),
                              if (cleanNotes.isNotEmpty)
                                Text(
                                  e.isVoided ? '[ملغى] $cleanNotes' : cleanNotes,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              Text(
                                BwPdfBuilder.formatTimestamp(
                                  BusinessClock.toCairoWallTime(e.occurredAt),
                                ),
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: <Widget>[
                            Text(
                              Money.fromPiasters(e.amountPiasters).formatEgp(),
                              style: TextStyle(
                                color: e.isVoided ? tokens.textMuted : tokens.danger,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (!e.isVoided && staff?.isAdmin == true)
                              TextButton(
                                onPressed: () async {
                                  final String? reason = await ref
                                      .read(queuedDialogProvider.notifier)
                                      .showPrompt(
                                        title: 'إلغاء بقيد عكسي',
                                        message: 'سبب الإلغاء:',
                                        initialValue: 'تصحيح',
                                      );
                                  if (reason == null || !mounted) return;
                                  await ref.read(expensesProvider.notifier).voidExpense(
                                    expenseId: e.id,
                                    reason: reason,
                                  );
                                },
                                child: const Text('عكس القيد'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
