import 'package:classico_pro/core/accounting/business_clock.dart';
import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/inventory/unit_catalog.dart';
import 'package:classico_pro/core/operations/inventory_bom_controller.dart';
import 'package:classico_pro/core/printing/bw_pdf_builder.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Displays immutable stock movement history for [ing] with Arabic labels.
Future<void> showDesktopStockHistoryDialog(
  BuildContext context,
  WidgetRef ref,
  RawIngredientRow ing,
) async {
  final InventoryBomState st = ref.read(inventoryBomProvider);
  final String uLabel = st.unitLabelFor(ing);
  final List<StockMovementRow> rows = await ref
      .read(inventoryBomProvider.notifier)
      .listMovements(ing.id);
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => AlertDialog(
      title: Text('حركات مخزون — ${ing.name}'),
      content: SizedBox(
        width: 540,
        height: 360,
        child: rows.isEmpty
            ? const Center(child: Text('لا توجد حركات مسجلة.'))
            : ListView.separated(
                itemCount: rows.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (BuildContext _, int i) {
                  final StockMovementRow m = rows[i];
                  final String typeAr = switch (m.movementType) {
                    'purchase' => 'شراء',
                    'sale_deduction' => 'خصم بيع/وصفة',
                    'void_reversal' => 'عكس إلغاء',
                    'waste' => 'هالك',
                    'stocktake_adjust' => 'تسوية جرد',
                    _ => m.movementType,
                  };
                  return ListTile(
                    dense: true,
                    title: Text(
                      '$typeAr — ${UnitCatalog.formatQty(m.qtyDelta)} $uLabel',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${BwPdfBuilder.formatTimestamp(BusinessClock.toCairoWallTime(m.createdAt))} · ${m.notes ?? ''}',
                    ),
                    trailing: Text(
                      Money.fromPiasters(m.totalCostPiasters).formatEgp(),
                      style: AppTypography.tabular(const TextStyle(fontSize: 12.5)),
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
