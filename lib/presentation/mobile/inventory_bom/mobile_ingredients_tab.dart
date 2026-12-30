import 'dart:async';

import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/inventory_bom_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MobileIngredientsTab extends ConsumerWidget {
  const MobileIngredientsTab({super.key, required this.state});
  final InventoryBomState state;

  Future<void> _addIngredient(BuildContext context, WidgetRef ref) async {
    final TextEditingController nameCtrl = TextEditingController();
    final TextEditingController minCtrl = TextEditingController(text: '0');
    String baseUnit = 'g';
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
                Text('إضافة خامة', style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'اسم الخامة'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: baseUnit,
                  decoration: const InputDecoration(labelText: 'الوحدة الأساسية'),
                  items: const <DropdownMenuItem<String>>[
                    DropdownMenuItem<String>(value: 'g', child: Text('جرام (g)')),
                    DropdownMenuItem<String>(value: 'ml', child: Text('مل (ml)')),
                    DropdownMenuItem<String>(value: 'pcs', child: Text('قطعة (pcs)')),
                  ],
                  onChanged: (v) {
                    if (v != null) setLocal(() => baseUnit = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: minCtrl,
                  textDirection: TextDirection.ltr,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'حد التنبيه الأدنى'),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: () async {
                    try {
                      await ref.read(inventoryBomProvider.notifier).saveIngredient(
                        name: nameCtrl.text,
                        baseUnit: baseUnit,
                        minThresholdScaled: ScaledQty.parse(minCtrl.text).scaled,
                      );
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    } on Exception catch (e) {
                      ref.read(toastProvider.notifier).error('$e');
                    }
                  },
                  child: const Text('حفظ'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    nameCtrl.dispose();
    minCtrl.dispose();
  }

  Future<void> _stockSheet(
    BuildContext context,
    WidgetRef ref,
    RawIngredientRow ing,
    String action,
  ) async {
    final TextEditingController qtyCtrl = TextEditingController();
    final TextEditingController costCtrl = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext ctx) => SafeArea(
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
              Text(
                '${action == 'purchase' ? 'شراء' : (action == 'waste' ? 'هالك' : 'جرد')} — ${ing.name}',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: 10),
              TextField(
                controller: qtyCtrl,
                textDirection: TextDirection.ltr,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: 'الكمية (${ing.baseUnit})'),
              ),
              if (action == 'purchase') ...<Widget>[
                const SizedBox(height: 10),
                TextField(
                  controller: costCtrl,
                  textDirection: TextDirection.ltr,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'إجمالي التكلفة (ج)'),
                ),
              ],
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () async {
                  try {
                    final ScaledQty q = ScaledQty.parse(qtyCtrl.text);
                    final ctrl = ref.read(inventoryBomProvider.notifier);
                    if (action == 'purchase') {
                      await ctrl.purchaseIngredient(
                        ingredientId: ing.id,
                        inputQty: q,
                        inputUnit: ing.baseUnit,
                        totalCostPiasters: Money.parseEgp(costCtrl.text).piasters,
                      );
                    } else if (action == 'waste') {
                      await ctrl.recordWaste(
                        ingredientId: ing.id,
                        inputQty: q,
                        inputUnit: ing.baseUnit,
                      );
                    } else {
                      await ctrl.adjustStocktake(
                        ingredientId: ing.id,
                        countedBaseQty: q,
                      );
                    }
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  } on Exception catch (e) {
                    ref.read(toastProvider.notifier).error('$e');
                  }
                },
                child: const Text('تنفيذ'),
              ),
            ],
          ),
        ),
      ),
    );
    qtyCtrl.dispose();
    costCtrl.dispose();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = AppTokens.of(context);
    final MobileDesignSystem ms = MobileDesignSystem.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          height: ms.minTouchTarget,
          child: FilledButton.icon(
            onPressed: () => unawaited(_addIngredient(context, ref)),
            icon: AppIcons.build(AppIcons.add, size: 18, color: tokens.onAccent),
            label: const Text('إضافة خامة جديدة'),
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: state.ingredients.isEmpty
              ? const Center(child: Text('لا توجد خامات مضافة بعد.'))
              : ListView.separated(
                  itemCount: state.ingredients.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (BuildContext _, int i) {
                    final RawIngredientRow ing = state.ingredients[i];
                    final bool low = state.lowStockIds.contains(ing.id);
                    return Container(
                      padding: EdgeInsetsDirectional.all(ms.cardPadding - 2),
                      decoration: BoxDecoration(
                        color: tokens.surface,
                        borderRadius: BorderRadius.circular(ms.cardRadius),
                        border: Border.all(
                          color: low ? tokens.warning : tokens.borderSubtle,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  ing.name,
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                              ),
                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: Text(
                                  '${ScaledQty.fromScaled(ing.currentQty).toDecimal4()} ${ing.baseUnit}',
                                  style: TextStyle(
                                    color: low ? tokens.warning : tokens.accent,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => unawaited(
                                    _stockSheet(context, ref, ing, 'purchase'),
                                  ),
                                  child: const Text('شراء'),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => unawaited(
                                    _stockSheet(context, ref, ing, 'waste'),
                                  ),
                                  child: const Text('هالك'),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => unawaited(
                                    _stockSheet(context, ref, ing, 'stocktake'),
                                  ),
                                  child: const Text('جرد'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
