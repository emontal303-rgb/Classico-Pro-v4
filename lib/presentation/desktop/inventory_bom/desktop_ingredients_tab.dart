import 'dart:async';

import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/inventory_bom_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/presentation/desktop/common/desktop_data_grid.dart';
import 'package:classico_pro/presentation/desktop/inventory_bom/desktop_ingredient_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Desktop Raw Ingredients tab (`g`/`ml`/`pcs` + low-stock alerts + purchase /
/// waste / stocktake + immutable movement history).
class DesktopIngredientsTab extends ConsumerWidget {
  const DesktopIngredientsTab({super.key, required this.state});
  final InventoryBomState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = AppTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            if (state.lowStockIds.isNotEmpty)
              Container(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: tokens.warningSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'نواقص: ${state.lowStockIds.length} خامة عند/تحت الحد الأدنى',
                  style: TextStyle(color: tokens.warning, fontWeight: FontWeight.w700),
                ),
              ),
            const Spacer(),
            FilledButton.icon(
              onPressed: () => unawaited(showDesktopIngredientEditorDialog(context, ref)),
              icon: AppIcons.build(AppIcons.add, size: 16, color: tokens.onAccent),
              label: const Text('إضافة خامة'),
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
                  DesktopGridColumn(label: 'الخامة', flex: 3),
                  DesktopGridColumn(label: 'الرصيد الحالي', flex: 2),
                  DesktopGridColumn(label: 'حد التنبيه', flex: 1),
                  DesktopGridColumn(label: 'متوسط التكلفة (WAC)', flex: 2),
                  DesktopGridColumn(label: 'إجراءات', fixedWidth: 230),
                ],
                rows: state.ingredients
                    .map((RawIngredientRow ing) {
                      final bool low = state.lowStockIds.contains(ing.id);
                      return DesktopGridRow(
                        key: ValueKey<String>(ing.id),
                        cells: <Widget>[
                          Row(
                            children: <Widget>[
                              Text(
                                ing.name,
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              if (low) ...<Widget>[
                                const SizedBox(width: 6),
                                AppIcons.build(
                                  AppIcons.warning,
                                  size: 15,
                                  color: tokens.warning,
                                ),
                              ],
                            ],
                          ),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              '${ScaledQty.fromScaled(ing.currentQty).toDecimal4()} ${ing.baseUnit}',
                              style: AppTypography.tabular(
                                Theme.of(context).textTheme.bodyMedium ??
                                    const TextStyle(fontSize: 13),
                              ).copyWith(
                                color: ing.currentQty < 0
                                    ? tokens.danger
                                    : (low ? tokens.warning : tokens.textPrimary),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Text(ScaledQty.fromScaled(ing.minThreshold).toDecimal4()),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              '${(ing.wacCostPiastersPerUnit / (ScaledQty.scale * 100)).toStringAsFixed(4)} ج/${ing.baseUnit}',
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              IconButton(
                                tooltip: 'شراء',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => unawaited(
                                  showDesktopStockActionDialog(context, ref, ing, 'purchase'),
                                ),
                                icon: AppIcons.build(AppIcons.add, size: 16, color: tokens.success),
                              ),
                              IconButton(
                                tooltip: 'هالك',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => unawaited(
                                  showDesktopStockActionDialog(context, ref, ing, 'waste'),
                                ),
                                icon: AppIcons.build(AppIcons.warning, size: 16, color: tokens.danger),
                              ),
                              IconButton(
                                tooltip: 'جرد',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => unawaited(
                                  showDesktopStockActionDialog(context, ref, ing, 'stocktake'),
                                ),
                                icon: AppIcons.build(AppIcons.scale, size: 16, color: tokens.info),
                              ),
                              IconButton(
                                tooltip: 'السجل',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => unawaited(
                                  showDesktopStockHistoryDialog(context, ref, ing),
                                ),
                                icon: AppIcons.build(AppIcons.history, size: 16, color: tokens.textSecondary),
                              ),
                              IconButton(
                                tooltip: 'تعديل',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => unawaited(
                                  showDesktopIngredientEditorDialog(context, ref, existing: ing),
                                ),
                                icon: AppIcons.build(AppIcons.edit, size: 16, color: tokens.accent),
                              ),
                            ],
                          ),
                        ],
                      );
                    })
                    .toList(growable: false),
                emptyChild: const Center(child: Text('لا توجد خامات مضافة بعد.')),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
