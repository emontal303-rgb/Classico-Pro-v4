import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/inventory/unit_catalog.dart';
import 'package:classico_pro/core/operations/inventory_bom_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens the Desktop add/edit Raw Ingredient dialog with rich display units
/// (`فتلة`, `جرام`, `مل`, `قطعة`, `كوب`, `كيس`, `زجاجة`, `علبة`, `شريحة`, ...).
Future<void> showDesktopIngredientEditorDialog(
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

  await showDialog<void>(
    context: context,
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
        return AlertDialog(
          title: Row(
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: tokens.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: AppIcons.build(
                    selectedDef.icon,
                    size: 19,
                    color: tokens.accent,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(existing == null ? 'إضافة خامة جديدة' : 'تعديل خامة'),
            ],
          ),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'اسم الخامة (مثال: فتلة ينسون، بن تركي، لبن)',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: selectable.any((u) => u.key == unitKey)
                      ? unitKey
                      : selectable.first.key,
                  decoration: const InputDecoration(
                    labelText: 'وحدة القياس / العد',
                  ),
                  items: selectable
                      .map(
                        (DisplayUnitDef u) => DropdownMenuItem<String>(
                          value: u.key,
                          child: Row(
                            children: <Widget>[
                              AppIcons.build(
                                u.icon,
                                size: 16,
                                color: tokens.accent,
                              ),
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
                const SizedBox(height: 12),
                TextField(
                  controller: minCtrl,
                  textDirection: TextDirection.ltr,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'حد التنبيه الأدنى (${selectedDef.label})',
                  ),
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
          ],
        );
      },
    ),
  );
  nameCtrl.dispose();
  minCtrl.dispose();
}
