import 'dart:async';

import 'package:classico_pro/core/accounting/business_clock.dart';
import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/catalog/expense_category_catalog.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/expenses_controller.dart';
import 'package:classico_pro/core/printing/bw_pdf_builder.dart';
import 'package:classico_pro/core/security/access_control_service.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/queued_dialog_service.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/common/desktop_data_grid.dart';
import 'package:classico_pro/presentation/desktop/expenses_hr/desktop_expense_form.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Desktop Expenses screen with exact 9 categories, linked `goods` raw
/// ingredient purchases (atomic WAC update), quick waste, and admin-only
/// append-only reversals (never hard-deletes!).
class DesktopExpensesView extends ConsumerStatefulWidget {
  const DesktopExpensesView({super.key});

  @override
  ConsumerState<DesktopExpensesView> createState() =>
      _DesktopExpensesViewState();
}

class _DesktopExpensesViewState extends ConsumerState<DesktopExpensesView> {
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() => ref.read(expensesProvider.notifier).refresh());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _voidExpense(ExpenseRow e) async {
    final String? reason = await ref.read(queuedDialogProvider.notifier).showPrompt(
      title: 'إلغاء مصروف بقيد عكسي',
      message: 'لن يُحذف السجل مالياً؛ سيُرحّل قيد عكسي ويعاد المخزون إن وُجد.',
      initialValue: 'تصحيح خطأ إدخال',
    );
    if (reason == null || !mounted) return;
    try {
      await ref.read(expensesProvider.notifier).voidExpense(
        expenseId: e.id,
        reason: reason,
      );
      if (mounted) ref.read(toastProvider.notifier).success('تم إلغاء المصروف بقيد عكسي.');
    } on Exception catch (err) {
      if (mounted) ref.read(toastProvider.notifier).error('$err');
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);
    final ExpensesState st = ref.watch(expensesProvider);
    final String q = _searchCtrl.text.trim().toLowerCase();
    final List<ExpenseRow> filtered = st.expenses
        .where((ExpenseRow e) {
          if (q.isEmpty) return true;
          final ExpenseCategoryDef cat =
              ExpenseCategoryCatalog.resolveForExpense(e.category, e.notes);
          final String noteText = ExpenseCategoryCatalog.displayNotes(e.notes);
          final String actor = st.staffNames[e.processedByUserId] ?? '';
          return cat.label.toLowerCase().contains(q) ||
              noteText.toLowerCase().contains(q) ||
              actor.toLowerCase().contains(q);
        })
        .toList(growable: false);

    return Padding(
      padding: EdgeInsetsDirectional.all(ds.panelPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DesktopExpenseFormCard(ingredients: st.ingredients),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              SizedBox(
                width: 280,
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'بحث بالفئة أو البيان أو الموظف...',
                    isDense: true,
                    prefixIcon: Icon(AppIcons.search, size: 18),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'مصروفات الوردية الحالية · تُؤرشف تلقائياً عند تقفيل اليومية',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: tokens.textMuted),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: tokens.dangerSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'إجمالي المصروفات الفعّالة: ${Money.fromPiasters(st.totalActivePiasters(filtered)).formatEgp()}',
                  style: AppTypography.tabular(
                    Theme.of(context).textTheme.labelLarge ??
                        const TextStyle(fontSize: 13),
                  ).copyWith(color: tokens.danger, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: tokens.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tokens.borderSubtle),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: DesktopDataGrid(
                  minWidth: 720,
                  columns: const <DesktopGridColumn>[
                    DesktopGridColumn(label: 'التاريخ والوقت', flex: 2),
                    DesktopGridColumn(label: 'الفئة', flex: 1),
                    DesktopGridColumn(label: 'الملاحظات', flex: 3),
                    DesktopGridColumn(label: 'المبلغ', flex: 1),
                    DesktopGridColumn(label: 'المسؤول', flex: 1),
                    DesktopGridColumn(label: 'إلغاء', fixedWidth: 64),
                  ],
                  rows: filtered
                      .map((ExpenseRow e) {
                        final ExpenseCategoryDef cat =
                            ExpenseCategoryCatalog.resolveForExpense(e.category, e.notes);
                        final String cleanNotes = ExpenseCategoryCatalog.displayNotes(e.notes);
                        final (Color fg, Color bg) =
                            ExpenseCategoryCatalog.badgeColors(tokens, cat.key);
                        return DesktopGridRow(
                          key: ValueKey<String>(e.id),
                          cells: <Widget>[
                            Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                BwPdfBuilder.formatTimestamp(
                                  BusinessClock.toCairoWallTime(e.occurredAt),
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsetsDirectional.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: bg,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  AppIcons.build(cat.icon, size: 14, color: fg),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      cat.label,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: fg,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Tooltip(
                              message: cleanNotes,
                              child: Text(
                                e.isVoided ? '[ملغى بقيد عكسي] $cleanNotes' : (cleanNotes.isEmpty ? '—' : cleanNotes),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: e.isVoided
                                    ? TextStyle(
                                        decoration: TextDecoration.lineThrough,
                                        color: tokens.textMuted,
                                      )
                                    : null,
                              ),
                            ),
                            Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                Money.fromPiasters(e.amountPiasters).formatEgp(),
                                style: AppTypography.tabular(
                                  Theme.of(context).textTheme.bodyMedium ??
                                      const TextStyle(fontSize: 13),
                                ).copyWith(
                                  color: e.isVoided
                                      ? tokens.textMuted
                                      : tokens.danger,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Text(st.staffNames[e.processedByUserId] ?? '—'),
                            (!e.isVoided &&
                                    ref
                                        .watch(accessControlProvider)
                                        .canDeleteOrVoid('expenses'))
                                ? IconButton(
                                    tooltip: 'إلغاء بقيد عكسي',
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () => unawaited(_voidExpense(e)),
                                    icon: AppIcons.build(
                                      AppIcons.arrowCounterClockwise,
                                      size: 16,
                                      color: tokens.warning,
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ],
                        );
                      })
                      .toList(growable: false),
                  emptyChild: const Center(
                    child: Text('لا توجد مصروفات للوردية الحالية. (المصروفات السابقة محفوظة في الأرشيف)'),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
