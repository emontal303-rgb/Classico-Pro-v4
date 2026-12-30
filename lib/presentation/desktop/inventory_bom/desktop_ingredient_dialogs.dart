import 'package:classico_pro/core/accounting/business_clock.dart';
import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/operations/inventory_bom_controller.dart';
import 'package:classico_pro/core/printing/bw_pdf_builder.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> showDesktopIngredientEditorDialog(
  BuildContext context,
  WidgetRef ref, {
  RawIngredientRow? existing,
}) async {
  final TextEditingController nameCtrl = TextEditingController(
    text: existing?.name ?? '',
  );
  final TextEditingController minCtrl = TextEditingController(
    text: existing == null
        ? '0'
        : ScaledQty.fromScaled(existing.minThreshold).toDecimal4(),
  );
  String baseUnit = existing?.baseUnit ?? 'g';

  await showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => StatefulBuilder(
      builder: (BuildContext _, StateSetter setLocal) => AlertDialog(
        title: Text(existing == null ? 'إضافة خامة جديدة' : 'تعديل خامة'),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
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
                  DropdownMenuItem<String>(value: 'ml', child: Text('ملليلتر (ml)')),
                  DropdownMenuItem<String>(value: 'pcs', child: Text('قطعة (pcs)')),
                ],
                onChanged: existing != null
                    ? null
                    : (String? v) {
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
                await ref.read(inventoryBomProvider.notifier).saveIngredient(
                  existingId: existing?.id,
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
  );
  nameCtrl.dispose();
  minCtrl.dispose();
}

Future<void> showDesktopStockActionDialog(
  BuildContext context,
  WidgetRef ref,
  RawIngredientRow ing,
  String action,
) async {
  final TextEditingController qtyCtrl = TextEditingController();
  final TextEditingController costCtrl = TextEditingController();
  final TextEditingController packCtrl = TextEditingController(text: '12');
  final TextEditingController noteCtrl = TextEditingController();
  String unit = ing.baseUnit;
  final List<String> units = switch (ing.baseUnit) {
    'g' => const <String>['g', 'kg', 'mg'],
    'ml' => const <String>['ml', 'l'],
    _ => const <String>['pcs', 'dozen', 'pack'],
  };

  await showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => StatefulBuilder(
      builder: (BuildContext _, StateSetter setLocal) => AlertDialog(
        title: Text(
          switch (action) {
            'purchase' => 'شراء خامة — ${ing.name}',
            'waste' => 'تسجيل هالك — ${ing.name}',
            _ => 'تسوية جرد — ${ing.name}',
          },
        ),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                controller: qtyCtrl,
                textDirection: TextDirection.ltr,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: action == 'stocktake'
                      ? 'الكمية الفعلية (${ing.baseUnit})'
                      : 'الكمية',
                ),
              ),
              if (action != 'stocktake') ...<Widget>[
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: unit,
                  decoration: const InputDecoration(labelText: 'الوحدة'),
                  items: units
                      .map((String u) => DropdownMenuItem<String>(value: u, child: Text(u)))
                      .toList(growable: false),
                  onChanged: (String? v) {
                    if (v != null) setLocal(() => unit = v);
                  },
                ),
                if (unit == 'pack') ...<Widget>[
                  const SizedBox(height: 10),
                  TextField(
                    controller: packCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'عدد القطع بالعبوة'),
                  ),
                ],
              ],
              if (action == 'purchase') ...<Widget>[
                const SizedBox(height: 10),
                TextField(
                  controller: costCtrl,
                  textDirection: TextDirection.ltr,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'إجمالي التكلفة (ج)'),
                ),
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
                final ctrl = ref.read(inventoryBomProvider.notifier);
                if (action == 'purchase') {
                  await ctrl.purchaseIngredient(
                    ingredientId: ing.id,
                    inputQty: qty,
                    inputUnit: unit,
                    totalCostPiasters: Money.parseEgp(costCtrl.text).piasters,
                    packSize: unit == 'pack' ? int.tryParse(packCtrl.text) : null,
                    notes: noteCtrl.text,
                  );
                } else if (action == 'waste') {
                  await ctrl.recordWaste(
                    ingredientId: ing.id,
                    inputQty: qty,
                    inputUnit: unit,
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
      ),
    ),
  );
  qtyCtrl.dispose();
  costCtrl.dispose();
  packCtrl.dispose();
  noteCtrl.dispose();
}

Future<void> showDesktopStockHistoryDialog(
  BuildContext context,
  WidgetRef ref,
  RawIngredientRow ing,
) async {
  final List<StockMovementRow> rows = await ref
      .read(inventoryBomProvider.notifier)
      .listMovements(ing.id);
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => AlertDialog(
      title: Text('حركات مخزون — ${ing.name}'),
      content: SizedBox(
        width: 520,
        height: 360,
        child: rows.isEmpty
            ? const Center(child: Text('لا توجد حركات مسجلة.'))
            : ListView.separated(
                itemCount: rows.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (BuildContext _, int i) {
                  final StockMovementRow m = rows[i];
                  return ListTile(
                    dense: true,
                    title: Text(
                      '${m.movementType} — ${ScaledQty.fromScaled(m.qtyDelta).toDecimal4()} ${ing.baseUnit}',
                    ),
                    subtitle: Text(
                      '${BwPdfBuilder.formatTimestamp(BusinessClock.toCairoWallTime(m.createdAt))} · ${m.notes ?? ''}',
                    ),
                    trailing: Text(
                      Money.fromPiasters(m.totalCostPiasters).formatEgp(),
                    ),
                  );
                },
              ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('إغلاق'),
        ),
      ],
    ),
  );
}
