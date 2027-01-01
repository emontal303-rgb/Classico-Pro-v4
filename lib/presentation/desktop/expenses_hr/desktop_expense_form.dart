import 'dart:async';

import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/catalog/expense_category_catalog.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/expenses_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Top entry form for Desktop Expenses with 9 categories, optional `goods`
/// raw-ingredient purchase link, and quick waste modal.
class DesktopExpenseFormCard extends ConsumerStatefulWidget {
  const DesktopExpenseFormCard({super.key, required this.ingredients});
  final List<RawIngredientRow> ingredients;

  @override
  ConsumerState<DesktopExpenseFormCard> createState() =>
      _DesktopExpenseFormCardState();
}

class _DesktopExpenseFormCardState
    extends ConsumerState<DesktopExpenseFormCard> {
  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();
  final TextEditingController _qtyCtrl = TextEditingController();
  String _category = 'goods';
  String _paymentMethod = 'cash';
  bool _linkIngredient = false;
  String? _selectedIngredientId;
  String _purchaseUnit = 'g';

  @override
  void dispose() {
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    _qtyCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    try {
      final int amount = Money.parseEgp(_amountCtrl.text).piasters;
      final bool link =
          _category == 'goods' &&
          _linkIngredient &&
          _selectedIngredientId != null;
      await ref.read(expensesProvider.notifier).addExpense(
        category: _category,
        amountPiasters: amount,
        notes: _notesCtrl.text,
        paymentMethod: _paymentMethod,
        rawIngredientId: link ? _selectedIngredientId : null,
        inputQty: link ? ScaledQty.parse(_qtyCtrl.text) : null,
        inputUnit: link ? _purchaseUnit : null,
      );
      _amountCtrl.clear();
      _notesCtrl.clear();
      _qtyCtrl.clear();
      if (mounted) ref.read(toastProvider.notifier).success('تم تسجيل المصروف بنجاح.');
    } on Exception catch (e) {
      if (mounted) ref.read(toastProvider.notifier).error('$e');
    }
  }

  Future<void> _openQuickWaste() async {
    final List<RawIngredientRow> ings = widget.ingredients;
    if (ings.isEmpty) {
      ref.read(toastProvider.notifier).warning('أضف خامات أولاً من قائمة الأسعار.');
      return;
    }
    String ingId = ings.first.id;
    String unit = ings.first.baseUnit;
    final TextEditingController qCtrl = TextEditingController();
    final TextEditingController nCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext _, StateSetter setLocal) => AlertDialog(
          title: const Text('تسجيل هالك / تالف سريع'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                DropdownButtonFormField<String>(
                  initialValue: ingId,
                  decoration: const InputDecoration(labelText: 'الخامة'),
                  items: ings
                      .map(
                        (RawIngredientRow i) => DropdownMenuItem<String>(
                          value: i.id,
                          child: Text('${i.name} (${i.baseUnit})'),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (String? v) {
                    if (v != null) {
                      final picked = ings.firstWhere((i) => i.id == v);
                      setLocal(() {
                        ingId = v;
                        unit = picked.baseUnit;
                      });
                    }
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: qCtrl,
                  textDirection: TextDirection.ltr,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: 'الكمية ($unit)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nCtrl,
                  decoration: const InputDecoration(labelText: 'السبب / ملاحظات'),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  await ref.read(expensesProvider.notifier).recordQuickWaste(
                    rawIngredientId: ingId,
                    inputQty: ScaledQty.parse(qCtrl.text),
                    inputUnit: unit,
                    notes: nCtrl.text,
                  );
                  if (ctx.mounted) Navigator.of(ctx).pop();
                } on Exception catch (e) {
                  ref.read(toastProvider.notifier).error('$e');
                }
              },
              child: const Text('تسجيل الهالك'),
            ),
          ],
        ),
      ),
    );
    qCtrl.dispose();
    nCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    return Container(
      padding: const EdgeInsetsDirectional.all(14),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              SizedBox(
                width: 175,
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _category,
                  isDense: true,
                  decoration: const InputDecoration(labelText: 'الفئة'),
                  items: ExpenseCategoryCatalog.categories
                      .map((ExpenseCategoryDef c) {
                        final (Color fg, _) =
                            ExpenseCategoryCatalog.badgeColors(tokens, c.key);
                        return DropdownMenuItem<String>(
                          value: c.key,
                          child: Row(
                            children: <Widget>[
                              AppIcons.build(c.icon, size: 16, color: fg),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(c.label, overflow: TextOverflow.ellipsis),
                              ),
                            ],
                          ),
                        );
                      })
                      .toList(growable: false),
                  onChanged: (String? v) {
                    if (v != null) setState(() => _category = v);
                  },
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 120,
                child: TextField(
                  controller: _amountCtrl,
                  textDirection: TextDirection.ltr,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'المبلغ (ج)', isDense: true),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 136,
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _paymentMethod,
                  isDense: true,
                  decoration: const InputDecoration(labelText: 'الصرف من'),
                  items: const <DropdownMenuItem<String>>[
                    DropdownMenuItem<String>(value: 'cash', child: Text('نقدي')),
                    DropdownMenuItem<String>(value: 'instapay', child: Text('إنستاباي')),
                    DropdownMenuItem<String>(value: 'wallet', child: Text('محفظة كاش')),
                  ],
                  onChanged: (String? v) {
                    if (v != null) setState(() => _paymentMethod = v);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _notesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'ملاحظات / البيان',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () => unawaited(_submit()),
                icon: AppIcons.build(AppIcons.add, size: 16, color: tokens.onAccent),
                label: const Text('تسجيل'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => unawaited(_openQuickWaste()),
                icon: AppIcons.build(AppIcons.warning, size: 16, color: tokens.danger),
                label: const Text('تسجيل هالك'),
              ),
            ],
          ),
          if (_category == 'goods') ...<Widget>[
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Checkbox(
                  value: _linkIngredient,
                  onChanged: (bool? v) => setState(() => _linkIngredient = v ?? false),
                ),
                const Text('ربط بشراء خامة وإضافتها للمخزون تلقائياً'),
                if (_linkIngredient) ...<Widget>[
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 190,
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _selectedIngredientId,
                      isDense: true,
                      hint: const Text('اختر الخامة'),
                      items: widget.ingredients
                          .map(
                            (RawIngredientRow i) => DropdownMenuItem<String>(
                              value: i.id,
                              child: Text('${i.name} (${i.baseUnit})'),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: (String? v) {
                        if (v == null) return;
                        final picked = widget.ingredients.firstWhere((i) => i.id == v);
                        setState(() {
                          _selectedIngredientId = v;
                          _purchaseUnit = picked.baseUnit;
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 100,
                    child: TextField(
                      controller: _qtyCtrl,
                      textDirection: TextDirection.ltr,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'الكمية ($_purchaseUnit)',
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}
