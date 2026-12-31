import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/inventory/unit_catalog.dart';
import 'package:classico_pro/core/operations/inventory_bom_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:flutter/material.dart';

/// Live KPI strip for Desktop recipe editor (`سعر البيع` / `تكلفة` / `ربح`).
class DesktopRecipeSummaryStrip extends StatelessWidget {
  const DesktopRecipeSummaryStrip({
    super.key,
    required this.salePiasters,
    required this.costPiasters,
  });

  final int salePiasters;
  final int costPiasters;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final int profit = salePiasters - costPiasters;
    final String marginPct = salePiasters > 0
        ? '${((profit / salePiasters) * 100).round()}%'
        : '—';
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: 14,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: tokens.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Row(
        children: <Widget>[
          _Metric(
            label: 'سعر البيع',
            value: Money.fromPiasters(salePiasters).formatEgp(),
            color: tokens.textPrimary,
          ),
          _VerticalSep(tokens),
          _Metric(
            label: 'تكلفة المكوّنات',
            value: Money.fromPiasters(costPiasters).formatEgp(),
            color: tokens.warning,
          ),
          _VerticalSep(tokens),
          _Metric(
            label: 'الربح ($marginPct)',
            value: Money.fromPiasters(profit).formatEgp(),
            color: profit >= 0 ? tokens.success : tokens.danger,
          ),
        ],
      ),
    );
  }
}

/// Single editable ingredient row inside the Desktop recipe editor.
class DesktopRecipeLineCard extends StatelessWidget {
  const DesktopRecipeLineCard({
    super.key,
    required this.ing,
    required this.state,
    required this.qtyCtrl,
    required this.onChanged,
    required this.onRemove,
  });

  final RawIngredientRow ing;
  final InventoryBomState state;
  final TextEditingController qtyCtrl;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final DisplayUnitDef u = UnitCatalog.byKey(
      state.displayUnitKeyFor(ing),
      fallbackBaseUnit: ing.baseUnit,
    );
    int lineCost = 0;
    try {
      lineCost = ScaledQty.computeTotalCostPiasters(
        qtyScaled: ScaledQty.parse(qtyCtrl.text).scaled,
        unitCostPiastersScaled: ing.wacCostPiastersPerUnit,
      );
    } on Exception {
      lineCost = 0;
    }
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Row(
        children: <Widget>[
          AppIcons.build(u.icon, size: 17, color: tokens.accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              ing.name,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          SizedBox(
            width: 92,
            child: TextField(
              controller: qtyCtrl,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.center,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => onChanged(),
              decoration: const InputDecoration(
                isDense: true,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 8,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 58,
            child: Text(
              u.label,
              style: TextStyle(
                color: tokens.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          SizedBox(
            width: 80,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                Money.fromPiasters(lineCost).formatEgp(),
                textAlign: TextAlign.end,
                style: AppTypography.tabular(
                  const TextStyle(fontSize: 12),
                ).copyWith(color: tokens.textSecondary),
              ),
            ),
          ),
          IconButton(
            tooltip: 'إزالة',
            visualDensity: VisualDensity.compact,
            onPressed: onRemove,
            icon: AppIcons.build(
              AppIcons.delete,
              size: 16,
              color: tokens.danger,
            ),
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: <Widget>[
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: AppTokens.of(context).textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Text(
            value,
            style: AppTypography.tabular(
              const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ).copyWith(color: color),
          ),
        ),
      ],
    ),
  );
}

class _VerticalSep extends StatelessWidget {
  const _VerticalSep(this.tokens);
  final AppTokens tokens;

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 28,
    margin: const EdgeInsets.symmetric(horizontal: 8),
    color: tokens.borderSubtle,
  );
}
