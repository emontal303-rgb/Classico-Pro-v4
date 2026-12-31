import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/accounting/money_input_formatter.dart';
import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/inventory/unit_catalog.dart';
import 'package:classico_pro/core/operations/inventory_bom_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

export 'package:classico_pro/presentation/desktop/inventory_bom/desktop_ingredient_editor_dialog.dart';
export 'package:classico_pro/presentation/desktop/inventory_bom/desktop_stock_history_dialog.dart';

Future<void> showDesktopStockActionDialog(
  BuildContext context,
  WidgetRef ref,
  RawIngredientRow ing,
  String action,
) async {
  final InventoryBomState st = ref.read(inventoryBomProvider);
  final String displayKey = st.displayUnitKeyFor(ing);
  final DisplayUnitDef dispDef = UnitCatalog.byKey(
    displayKey,
    fallbackBaseUnit: ing.baseUnit,
  );
  final List<PurchaseUnitOption> options = action == 'waste'
      ? UnitCatalog.wasteOptionsFor(displayKey, ing.baseUnit)
      : UnitCatalog.purchaseOptionsFor(displayKey, ing.baseUnit);

  final TextEditingController qtyCtrl = TextEditingController();
  final TextEditingController costCtrl = TextEditingController();
  final TextEditingController packCtrl = TextEditingController(
    text: (options.firstWhere(
      (PurchaseUnitOption o) => o.requiresPackSize,
      orElse: () => options.first,
    )).defaultPackSize.toString(),
  );
  final TextEditingController noteCtrl = TextEditingController();
  String selectedOptKey = options.first.key;

  await showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => StatefulBuilder(
      builder: (BuildContext _, StateSetter setLocal) {
        final AppTokens tokens = AppTokens.of(ctx);
        final PurchaseUnitOption opt = options.firstWhere(
          (PurchaseUnitOption o) => o.key == selectedOptKey,
          orElse: () => options.first,
        );

        // Live preview calculation for purchase inflows
        int previewBaseScaled = 0;
        int previewTotalCost = 0;
        try {
          final ScaledQty q = ScaledQty.parse(qtyCtrl.text);
          if (opt.requiresPackSize) {
            final int pack = int.tryParse(packCtrl.text.trim()) ?? 0;
            if (pack > 0) previewBaseScaled = q.scaled * pack;
          } else {
            previewBaseScaled = q.scaled * opt.fixedMultiplier;
          }
          previewTotalCost = Money.parseEgp(costCtrl.text).piasters;
        } on Exception {
          previewBaseScaled = 0;
        }
        final double previewUnitCost = previewBaseScaled > 0
            ? (previewTotalCost / 100.0) / (previewBaseScaled / ScaledQty.scale)
            : 0;

        return AlertDialog(
          title: Row(
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: (action == 'purchase'
                          ? tokens.success
                          : (action == 'waste' ? tokens.danger : tokens.info))
                      .withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: AppIcons.build(
                    action == 'purchase'
                        ? AppIcons.add
                        : (action == 'waste'
                              ? AppIcons.warning
                              : AppIcons.scale),
                    size: 19,
                    color: action == 'purchase'
                        ? tokens.success
                        : (action == 'waste' ? tokens.danger : tokens.info),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  switch (action) {
                    'purchase' => 'شراء خامة — ${ing.name}',
                    'waste' => 'تسجيل هالك — ${ing.name}',
                    _ => 'تسوية جرد — ${ing.name}',
                  },
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (action != 'stocktake') ...<Widget>[
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: selectedOptKey,
                    decoration: const InputDecoration(labelText: 'طريقة الإدخال'),
                    items: options
                        .map(
                          (PurchaseUnitOption o) => DropdownMenuItem<String>(
                            value: o.key,
                            child: Text(o.label),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (String? v) {
                      if (v != null) setLocal(() => selectedOptKey = v);
                    },
                  ),
                  const SizedBox(height: 10),
                ],
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: qtyCtrl,
                        textDirection: TextDirection.ltr,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (_) => setLocal(() {}),
                        decoration: InputDecoration(
                          labelText: action == 'stocktake'
                              ? 'الكمية الفعلية (${dispDef.label})'
                              : (opt.requiresPackSize
                                    ? 'عدد العلب / العبوات'
                                    : 'الكمية'),
                        ),
                      ),
                    ),
                    if (action != 'stocktake' && opt.requiresPackSize) ...<Widget>[
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: packCtrl,
                          textDirection: TextDirection.ltr,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setLocal(() {}),
                          decoration: InputDecoration(
                            labelText: 'داخل كل علبة (${dispDef.pluralLabel})',
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (action == 'purchase') ...<Widget>[
                  const SizedBox(height: 10),
                  TextField(
                    controller: costCtrl,
                    textDirection: TextDirection.ltr,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: const <MoneyTextInputFormatter>[
                      MoneyTextInputFormatter(),
                    ],
                    onChanged: (_) => setLocal(() {}),
                    decoration: const InputDecoration(
                      labelText: 'إجمالي التكلفة (ج.م)',
                    ),
                  ),
                  if (previewBaseScaled > 0) ...<Widget>[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.successSoft,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: tokens.success.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        children: <Widget>[
                          AppIcons.build(
                            AppIcons.check,
                            size: 16,
                            color: tokens.success,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'سيُضاف: +${UnitCatalog.formatQty(previewBaseScaled)} ${dispDef.label}'
                              '${previewUnitCost > 0 ? ' · تكلفة الـ${dispDef.label}: ${previewUnitCost.toStringAsFixed(2)} ج' : ''}',
                              style: AppTypography.tabular(
                                TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: tokens.success,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(labelText: 'ملاحظات'),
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
                  final ScaledQty qty = ScaledQty.parse(qtyCtrl.text);
                  final int? pack = opt.requiresPackSize
                      ? int.tryParse(packCtrl.text.trim())
                      : null;
                  final ctrl = ref.read(inventoryBomProvider.notifier);
                  final String autoNote = noteCtrl.text.trim().isNotEmpty
                      ? noteCtrl.text.trim()
                      : (opt.requiresPackSize && pack != null
                            ? 'شراء ${UnitCatalog.formatQty(qty.scaled)} عبوة × $pack ${dispDef.label}'
                            : '');
                  if (action == 'purchase') {
                    await ctrl.purchaseIngredient(
                      ingredientId: ing.id,
                      inputQty: qty,
                      inputUnit: opt.unitCode,
                      totalCostPiasters: Money.parseEgp(costCtrl.text).piasters,
                      packSize: pack,
                      notes: autoNote,
                    );
                  } else if (action == 'waste') {
                    await ctrl.recordWaste(
                      ingredientId: ing.id,
                      inputQty: qty,
                      inputUnit: opt.unitCode,
                      notes: noteCtrl.text,
                    );
                  } else {
                    await ctrl.adjustStocktake(
                      ingredientId: ing.id,
                      countedBaseQty: qty,
                      notes: noteCtrl.text,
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
        );
      },
    ),
  );
  qtyCtrl.dispose();
  costCtrl.dispose();
  packCtrl.dispose();
  noteCtrl.dispose();
}
