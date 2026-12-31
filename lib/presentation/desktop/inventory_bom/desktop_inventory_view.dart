import 'dart:async';

import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/inventory_bom_controller.dart';
import 'package:classico_pro/presentation/desktop/inventory_bom/desktop_device_pricing_tab.dart';
import 'package:classico_pro/presentation/desktop/inventory_bom/desktop_ingredients_tab.dart';
import 'package:classico_pro/presentation/desktop/inventory_bom/desktop_menu_tab.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Desktop Inventory & BOM hub (`قائمة الأصناف` + `الخامات والمخزون` + `تسعير الأجهزة`).
/// Recipes are integrated directly inside Menu Items & Ingredients for clarity.
class DesktopInventoryView extends ConsumerStatefulWidget {
  const DesktopInventoryView({super.key});

  @override
  ConsumerState<DesktopInventoryView> createState() =>
      _DesktopInventoryViewState();
}

class _DesktopInventoryViewState extends ConsumerState<DesktopInventoryView> {
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(
      () => ref.read(inventoryBomProvider.notifier).refresh(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);
    final InventoryBomState st = ref.watch(inventoryBomProvider);
    final int alertCount = st.lowStockIds.length + st.negativeStockIds.length;

    return Padding(
      padding: EdgeInsetsDirectional.all(ds.panelPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SegmentedButton<int>(
              segments: <ButtonSegment<int>>[
                ButtonSegment<int>(
                  value: 0,
                  label: Text('قائمة الأصناف (${st.menuItems.length})'),
                  icon: AppIcons.build(AppIcons.menuRegular, size: 16),
                ),
                ButtonSegment<int>(
                  value: 1,
                  label: Text(
                    alertCount == 0
                        ? 'الخامات والمخزون (${st.ingredients.length})'
                        : 'الخامات والمخزون ($alertCount!)',
                  ),
                  icon: AppIcons.build(AppIcons.packageBox, size: 16),
                ),
                ButtonSegment<int>(
                  value: 2,
                  label: const Text('تسعير الأجهزة'),
                  icon: AppIcons.build(AppIcons.tag, size: 16),
                ),
              ],
              selected: <int>{_tabIndex},
              onSelectionChanged: (Set<int> s) =>
                  setState(() => _tabIndex = s.first),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: switch (_tabIndex) {
              0 => DesktopMenuTab(state: st),
              1 => DesktopIngredientsTab(state: st),
              _ => const DesktopDevicePricingTab(),
            },
          ),
        ],
      ),
    );
  }
}
