import 'dart:async';

import 'package:classico_pro/core/operations/inventory_bom_controller.dart';
import 'package:classico_pro/presentation/mobile/inventory_bom/mobile_device_pricing_tab.dart';
import 'package:classico_pro/presentation/mobile/inventory_bom/mobile_ingredients_tab.dart';
import 'package:classico_pro/presentation/mobile/inventory_bom/mobile_menu_tab.dart';
import 'package:classico_pro/presentation/mobile/inventory_bom/mobile_recipes_tab.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MobileInventoryView extends ConsumerStatefulWidget {
  const MobileInventoryView({super.key});

  @override
  ConsumerState<MobileInventoryView> createState() =>
      _MobileInventoryViewState();
}

class _MobileInventoryViewState extends ConsumerState<MobileInventoryView> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(
      () => ref.read(inventoryBomProvider.notifier).refresh(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final MobileDesignSystem ms = MobileDesignSystem.of(context);
    final InventoryBomState st = ref.watch(inventoryBomProvider);

    return Padding(
      padding: EdgeInsetsDirectional.all(ms.screenPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SegmentedButton<int>(
            segments: <ButtonSegment<int>>[
              const ButtonSegment<int>(value: 0, label: Text('الأصناف')),
              ButtonSegment<int>(
                value: 1,
                label: Text(
                  st.lowStockIds.isEmpty
                      ? 'الخامات'
                      : 'الخامات (${st.lowStockIds.length})',
                ),
              ),
              const ButtonSegment<int>(value: 2, label: Text('الوصفات')),
              const ButtonSegment<int>(value: 3, label: Text('التسعير')),
            ],
            selected: <int>{_tab},
            onSelectionChanged: (Set<int> s) => setState(() => _tab = s.first),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: switch (_tab) {
              0 => MobileMenuTab(state: st),
              1 => MobileIngredientsTab(state: st),
              2 => MobileRecipesTab(state: st),
              _ => const MobileDevicePricingTab(),
            },
          ),
        ],
      ),
    );
  }
}
