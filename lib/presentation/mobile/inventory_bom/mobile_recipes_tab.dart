import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/inventory_bom_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MobileRecipesTab extends ConsumerStatefulWidget {
  const MobileRecipesTab({super.key, required this.state});
  final InventoryBomState state;

  @override
  ConsumerState<MobileRecipesTab> createState() => _MobileRecipesTabState();
}

class _MobileRecipesTabState extends ConsumerState<MobileRecipesTab> {
  String? _selectedMenuId;
  String? _loadedForId;
  String? _addIngId;
  int _ingDropdownKey = 0;
  final List<({String ingId, TextEditingController qtyCtrl})> _lines =
      <({String ingId, TextEditingController qtyCtrl})>[];

  @override
  void dispose() {
    for (final l in _lines) {
      l.qtyCtrl.dispose();
    }
    super.dispose();
  }

  void _sync(String? menuId) {
    if (menuId == null || _loadedForId == menuId) return;
    for (final l in _lines) {
      l.qtyCtrl.dispose();
    }
    _lines.clear();
    _loadedForId = menuId;
    final List<RecipeItemRow> existing =
        widget.state.recipesByMenuItem[menuId] ?? const <RecipeItemRow>[];
    for (final RecipeItemRow r in existing) {
      _lines.add((
        ingId: r.rawIngredientId,
        qtyCtrl: TextEditingController(
          text: ScaledQty.fromScaled(r.qtyBaseUnits).toDecimal4(),
        ),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final MobileDesignSystem ms = MobileDesignSystem.of(context);
    if (_selectedMenuId == null && widget.state.menuItems.isNotEmpty) {
      _selectedMenuId = widget.state.menuItems.first.id;
    }
    _sync(_selectedMenuId);

    if (widget.state.menuItems.isEmpty) {
      return const Center(child: Text('أضف أصنافاً أولاً لإعداد الوصفات.'));
    }

    final int estCost = _lines.fold<int>(0, (int sum, l) {
      final RawIngredientRow? ing = widget.state.findIngredient(l.ingId);
      if (ing == null) return sum;
      try {
        return sum +
            ScaledQty.computeTotalCostPiasters(
              qtyScaled: ScaledQty.parse(l.qtyCtrl.text).scaled,
              unitCostPiastersScaled: ing.wacCostPiastersPerUnit,
            );
      } on Exception {
        return sum;
      }
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        DropdownButtonFormField<String>(
          initialValue: _selectedMenuId,
          decoration: const InputDecoration(labelText: 'اختر الصنف'),
          items: widget.state.menuItems
              .map(
                (m) => DropdownMenuItem<String>(value: m.id, child: Text(m.name)),
              )
              .toList(growable: false),
          onChanged: (v) => setState(() => _selectedMenuId = v),
        ),
        const SizedBox(height: 8),
        Text(
          'التكلفة التقديرية: ${Money.fromPiasters(estCost).formatEgp()}',
          style: TextStyle(color: tokens.accent, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            Expanded(
              child: DropdownButtonFormField<String>(
                key: ValueKey<int>(_ingDropdownKey),
                isExpanded: true,
                initialValue: _addIngId,
                isDense: true,
                hint: const Text('إضافة خامة'),
                items: widget.state.ingredients
                    .where((ing) => _lines.every((l) => l.ingId != ing.id))
                    .map(
                      (ing) => DropdownMenuItem<String>(
                        value: ing.id,
                        child: Text('${ing.name} (${ing.baseUnit})'),
                      ),
                    )
                    .toList(growable: false),
                onChanged: (v) => setState(() => _addIngId = v),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _addIngId == null
                  ? null
                  : () => setState(() {
                      _lines.add((
                        ingId: _addIngId!,
                        qtyCtrl: TextEditingController(text: '10'),
                      ));
                      _addIngId = null;
                      _ingDropdownKey++;
                    }),
              child: const Text('إضافة'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: ListView.builder(
            itemCount: _lines.length,
            itemBuilder: (BuildContext _, int i) {
              final l = _lines[i];
              final RawIngredientRow? ing = widget.state.findIngredient(l.ingId);
              return ListTile(
                contentPadding: EdgeInsetsDirectional.zero,
                title: Text(ing?.name ?? 'خامة'),
                trailing: SizedBox(
                  width: 150,
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: l.qtyCtrl,
                          onChanged: (_) => setState(() {}),
                          textDirection: TextDirection.ltr,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            suffixText: ing?.baseUnit ?? '',
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => setState(() {
                          l.qtyCtrl.dispose();
                          _lines.removeAt(i);
                        }),
                        icon: AppIcons.build(
                          AppIcons.close,
                          size: 16,
                          color: tokens.danger,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        SizedBox(
          height: ms.primaryActionHeight,
          child: FilledButton(
            onPressed: () async {
              try {
                final List<RecipeLineDraft> drafts = _lines
                    .map(
                      (l) => RecipeLineDraft(
                        rawIngredientId: l.ingId,
                        qtyBaseUnitsScaled: ScaledQty.parse(l.qtyCtrl.text).scaled,
                      ),
                    )
                    .toList(growable: false);
                await ref.read(inventoryBomProvider.notifier).saveRecipe(
                  menuItemId: _selectedMenuId!,
                  lines: drafts,
                );
                if (mounted) {
                  ref.read(toastProvider.notifier).success('تم حفظ الوصفة.');
                }
              } on Exception catch (e) {
                if (mounted) ref.read(toastProvider.notifier).error('$e');
              }
            },
            child: const Text('حفظ الوصفة'),
          ),
        ),
      ],
    );
  }
}
