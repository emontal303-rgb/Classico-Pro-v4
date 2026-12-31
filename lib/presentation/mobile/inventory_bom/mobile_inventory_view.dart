import 'dart:async';

import 'package:classico_pro/core/operations/inventory_bom_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/presentation/mobile/inventory_bom/mobile_device_pricing_tab.dart';
import 'package:classico_pro/presentation/mobile/inventory_bom/mobile_ingredients_tab.dart';
import 'package:classico_pro/presentation/mobile/inventory_bom/mobile_menu_tab.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Mobile Inventory & BOM hub with 3 crisp single-line tabs.
/// Recipes live directly inside Menu Items & Ingredients.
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
    final AppTokens tokens = AppTokens.of(context);
    final InventoryBomState st = ref.watch(inventoryBomProvider);
    final int alertCount = st.lowStockIds.length + st.negativeStockIds.length;
    final List<String> labels = <String>[
      'الأصناف',
      alertCount == 0 ? 'الخامات' : 'الخامات ($alertCount)',
      'التسعير',
    ];
    final Color activeFg = tokens.isDark ? tokens.accent : tokens.accentStrong;

    return Padding(
      padding: EdgeInsetsDirectional.all(ms.screenPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: tokens.borderSubtle),
            ),
            child: Row(
              children: <Widget>[
                for (int i = 0; i < labels.length; i++)
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _tab = i),
                      borderRadius: BorderRadius.circular(10),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        height: 44,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          color: _tab == i
                              ? tokens.accentSoft
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _tab == i
                                ? activeFg.withValues(alpha: 0.6)
                                : Colors.transparent,
                          ),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            labels[i],
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: _tab == i
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: _tab == i
                                  ? activeFg
                                  : tokens.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: switch (_tab) {
              0 => MobileMenuTab(state: st),
              1 => MobileIngredientsTab(state: st),
              _ => const MobileDevicePricingTab(),
            },
          ),
        ],
      ),
    );
  }
}
