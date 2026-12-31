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

Future<void> showMobileIngredientEditorSheet(
  BuildContext context,
  WidgetRef ref, {
  RawIngredientRow? existing,
}) async {
  final InventoryBomState st = ref.read(inventoryBomProvider);
  final TextEditingController nameCtrl = TextEditingController(
    text: existing?.name ?? '',
  );
  String unitKey = existing == null ? 'bag' : st.displayUnitKeyFor(existing);
  final TextEditingController minCtrl = TextEditingController(
    text: existing == null
        ? UnitCatalog.byKey(unitKey).defaultMinHint
        : UnitCatalog.formatQty(existing.minThreshold).replaceAll(',', ''),
  );

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext ctx) => StatefulBuilder(
      builder: (BuildContext _, StateSetter setLocal) {
        final AppTokens tokens = AppTokens.of(ctx);
        final DisplayUnitDef selectedDef = UnitCatalog.byKey(
          unitKey,
          fallbackBaseUnit: existing?.baseUnit ?? 'pcs',
        );
        final List<DisplayUnitDef> selectable = existing == null
            ? UnitCatalog.units
            : UnitCatalog.units
                  .where((DisplayUnitDef u) => u.baseUnit == existing.baseUnit)
                  .toList(growable: false);
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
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
                  existing == null ? 'إضافة خامة جديدة' : 'تعديل خامة',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'اسم الخامة (مثال: فتلة ينسون)',
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: selectable.any((u) => u.key == unitKey)
                      ? unitKey
                      : selectable.first.key,
                  decoration: const InputDecoration(labelText: 'وحدة القياس'),
                  items: selectable
                      .map(
                        (DisplayUnitDef u) => DropdownMenuItem<String>(
                          value: u.key,
                          child: Row(
                            children: <Widget>[
                              AppIcons.build(u.icon, size: 16, color: tokens.accent),
                              const SizedBox(width: 8),
                              Text('${u.label} (${u.baseUnit})'),
                            ],
                          ),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (String? v) {
                    if (v != null) {
                      setLocal(() {
                        unitKey = v;
                        if (existing == null) {
                          minCtrl.text = UnitCatalog.byKey(v).defaultMinHint;
                        }
                      });
                    }
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: minCtrl,
                  textDirection: TextDirection.ltr,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'حد التنبيه (${selectedDef.label})',
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: () async {
                      try {
                        final DisplayUnitDef def = UnitCatalog.byKey(unitKey);
                        await ref.read(inventoryBomProvider.notifier).saveIngredient(
                          existingId: existing?.id,
                          name: nameCtrl.text,
                          baseUnit: def.baseUnit,
                          displayUnitKey: def.key,
                          minThresholdScaled: ScaledQty.parse(minCtrl.text).scaled,
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      } on Exception catch (e) {
                        ref.read(toastProvider.notifier).error('$e');
                      }
                    },
                    child: const Text('حفظ'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
  nameCtrl.dispose();
  minCtrl.dispose();
}

Future<void> showMobileStockActionSheet(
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
  String selectedOptKey = options.first.key;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext ctx) => StatefulBuilder(
      builder: (BuildContext _, StateSetter setLocal) {
        final AppTokens tokens = AppTokens.of(ctx);
        final PurchaseUnitOption opt = options.firstWhere(
          (PurchaseUnitOption o) => o.key == selectedOptKey,
          orElse: () => options.first,
        );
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

        return SafeArea(
          top: false,
          child: SingleChildScrollView(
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
                const SizedBox(height: 12),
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
                                    ? 'عدد العلب'
                                    : 'الكمية'),
                        ),
                      ),
                    ),
                    if (action != 'stocktake' && opt.requiresPackSize) ...<Widget>[
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: packCtrl,
                          textDirection: TextDirection.ltr,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setLocal(() {}),
                          decoration: InputDecoration(
                            labelText: 'داخل العلبة (${dispDef.pluralLabel})',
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
                      ),
                      child: Text(
                        'سيُضاف: +${UnitCatalog.formatQty(previewBaseScaled)} ${dispDef.label}'
                        '${previewTotalCost > 0 ? ' · ${((previewTotalCost / 100.0) / (previewBaseScaled / ScaledQty.scale)).toStringAsFixed(2)} ج/${dispDef.label}' : ''}',
                        style: AppTypography.tabular(
                          TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: tokens.success,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
                const SizedBox(height: 14),
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: () async {
                      try {
                        final ScaledQty q = ScaledQty.parse(qtyCtrl.text);
                        final int? pack = opt.requiresPackSize
                            ? int.tryParse(packCtrl.text.trim())
                            : null;
                        final ctrl = ref.read(inventoryBomProvider.notifier);
                        if (action == 'purchase') {
                          await ctrl.purchaseIngredient(
                            ingredientId: ing.id,
                            inputQty: q,
                            inputUnit: opt.unitCode,
                            totalCostPiasters: Money.parseEgp(costCtrl.text).piasters,
                            packSize: pack,
                          );
                        } else if (action == 'waste') {
                          await ctrl.recordWaste(
                            ingredientId: ing.id,
                            inputQty: q,
                            inputUnit: opt.unitCode,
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
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
  qtyCtrl.dispose();
  costCtrl.dispose();
  packCtrl.dispose();
}
