import 'dart:async';

import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/inventory_bom_controller.dart';
import 'package:classico_pro/presentation/desktop/inventory_bom/desktop_device_pricing_tab.dart';
import 'package:classico_pro/presentation/desktop/inventory_bom/desktop_ingredients_tab.dart';
import 'package:classico_pro/presentation/desktop/inventory_bom/desktop_menu_tab.dart';
import 'package:classico_pro/presentation/desktop/inventory_bom/desktop_recipes_tab.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Desktop Inventory & BOM hub (`قائمة الأسعار` + `الخامات والمخزون` + `الوصفات`).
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
                  label: const Text('قائمة الأصناف'),
                  icon: AppIcons.build(AppIcons.menuRegular, size: 16),
                ),
                ButtonSegment<int>(
                  value: 1,
                  label: Text(
                    st.lowStockIds.isEmpty
                        ? 'الخامات والمخزون'
                        : 'الخامات (${st.lowStockIds.length}!)',
                  ),
                  icon: AppIcons.build(AppIcons.packageBox, size: 16),
                ),
                ButtonSegment<int>(
                  value: 2,
                  label: const Text('الوصفات (BOM)'),
                  icon: AppIcons.build(AppIcons.flask, size: 16),
                ),
                ButtonSegment<int>(
                  value: 3,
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
              2 => DesktopRecipesTab(state: st),
              _ => const DesktopDevicePricingTab(),
            },
          ),
        ],
      ),
    );
  }
}
