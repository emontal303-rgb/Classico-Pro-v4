import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/accounting/money_input_formatter.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/gaming_rooms_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/presentation/desktop/gaming_rooms/desktop_room_orders_corner.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:flutter/material.dart';

/// Left side panel (`إعدادات الجهاز` + `ركن الطلبات`) matching
/// `docs/assets/devices_reference.jpg`, including the dynamic pricing type
/// dropdown directly above `سعر الساعة`.
class DesktopRoomSidePanel extends StatefulWidget {
  const DesktopRoomSidePanel({
    super.key,
    required this.room,
    required this.pricingTypes,
    required this.menuItems,
    required this.onStartSession,
    required this.onStopAndCheckout,
    required this.onOpenTransferToRoom,
    required this.onOpenTransferToLounge,
    required this.onAddOrder,
    required this.onRemoveOrder,
    required this.onShowAllOrders,
  });

  final GamingRoomVm? room;
  final List<DevicePricingTypeRow> pricingTypes;
  final List<MenuItemRow> menuItems;
  final void Function(String? pricingTypeId, int ratePiasters, int prepaidMin)
  onStartSession;
  final VoidCallback onStopAndCheckout;
  final VoidCallback onOpenTransferToRoom;
  final VoidCallback onOpenTransferToLounge;
  final void Function(MenuItemRow item, int qty) onAddOrder;
  final ValueChanged<SessionOrderRow> onRemoveOrder;
  final VoidCallback onShowAllOrders;

  @override
  State<DesktopRoomSidePanel> createState() => _DesktopRoomSidePanelState();
}

class _DesktopRoomSidePanelState extends State<DesktopRoomSidePanel> {
  final TextEditingController _rateCtrl = TextEditingController();
  final TextEditingController _prepaidCtrl = TextEditingController(text: '60');
  String? _syncedDeviceId;
  String? _syncedSessionId;
  String? _selectedPricingTypeId;
  bool _prepaidEnabled = false;

  @override
  void dispose() {
    _rateCtrl.dispose();
    _prepaidCtrl.dispose();
    super.dispose();
  }

  void _syncFromRoom(GamingRoomVm? room) {
    if (room == null) return;
    final SessionRow? s = room.runningSession;
    if (_syncedDeviceId == room.device.id && _syncedSessionId == s?.id) return;
    _syncedDeviceId = room.device.id;
    _syncedSessionId = s?.id;
    _selectedPricingTypeId = s?.pricingTypeId ?? room.device.pricingTypeId;
    final int rate = s?.hourlyRatePiasters ?? room.device.hourlyRatePiasters;
    _rateCtrl.text = Money.fromPiasters(rate).formatEgp(withCurrency: false);
    if (s != null && s.prepaidSeconds > 0) {
      _prepaidEnabled = true;
      _prepaidCtrl.text = (s.prepaidSeconds ~/ 60).toString();
    } else {
      _prepaidEnabled = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);
    final GamingRoomVm? room = widget.room;
    _syncFromRoom(room);
    final bool running = room?.isRunning ?? false;

    return Container(
      padding: EdgeInsetsDirectional.all(ds.panelPadding),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(ds.cardRadius + 2),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: room == null
          ? Center(
              child: Text(
                'اختر جهازاً من الجدول',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: tokens.textSecondary,
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    AppIcons.build(
                      AppIcons.monitoringActive,
                      size: 18,
                      color: tokens.purple,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'إعدادات الجهاز',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.accentSoft,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: tokens.accent),
                      ),
                      child: Text(
                        room.device.name,
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: tokens.accent,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // REQUIRED: Dynamic pricing type dropdown DIRECTLY above سعر الساعة
                Text(
                  'نوع الجهاز / الفئة',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: tokens.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: widget.pricingTypes.any(
                    (DevicePricingTypeRow p) => p.id == _selectedPricingTypeId,
                  )
                      ? _selectedPricingTypeId
                      : null,
                  decoration: const InputDecoration(
                    hintText: 'اختر الفئة',
                    contentPadding: EdgeInsetsDirectional.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                  items: widget.pricingTypes
                      .map(
                        (DevicePricingTypeRow p) => DropdownMenuItem<String>(
                          value: p.id,
                          child: Text(
                            '${p.name} (${Money.fromPiasters(p.hourlyRatePiasters).formatEgp()})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: running
                      ? null
                      : (String? id) {
                          setState(() {
                            _selectedPricingTypeId = id;
                            final DevicePricingTypeRow? pt = widget.pricingTypes
                                .where((DevicePricingTypeRow p) => p.id == id)
                                .firstOrNull;
                            if (pt != null) {
                              _rateCtrl.text = Money.fromPiasters(
                                pt.hourlyRatePiasters,
                              ).formatEgp(withCurrency: false);
                            }
                          });
                        },
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Text('سعر الساعة', style: Theme.of(context).textTheme.labelLarge),
                    const Spacer(),
                    SizedBox(
                      width: 118,
                      child: TextField(
                        controller: _rateCtrl,
                        enabled: !running,
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.center,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: const <MoneyTextInputFormatter>[
                          MoneyTextInputFormatter(),
                        ],
                        style: AppTypography.tabular(
                          Theme.of(context).textTheme.titleMedium ??
                              const TextStyle(fontSize: 15),
                        ),
                        decoration: const InputDecoration(
                          isDense: true,
                          suffixText: 'ج',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: MergeSemantics(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: running
                              ? null
                              : () => setState(
                                    () => _prepaidEnabled = !_prepaidEnabled,
                                  ),
                          child: Row(
                            children: <Widget>[
                              Checkbox(
                                value: _prepaidEnabled,
                                onChanged: running
                                    ? null
                                    : (bool? v) => setState(
                                          () => _prepaidEnabled = v ?? false,
                                        ),
                              ),
                              Expanded(
                                child: Text(
                                  'الدفع المسبق (\u2066Prepaid\u2069)',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (_prepaidEnabled)
                      SizedBox(
                        width: 78,
                        child: TextField(
                          controller: _prepaidCtrl,
                          enabled: !running,
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.center,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            isDense: true,
                            suffixText: 'د',
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                if (!running)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: tokens.success,
                      foregroundColor: tokens.canvas,
                      minimumSize: const Size.fromHeight(44),
                    ),
                    onPressed: () {
                      final int rate;
                      try {
                        rate = Money.parseEgp(_rateCtrl.text.trim()).piasters;
                      } on Exception {
                        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                          const SnackBar(content: Text('سعر الساعة غير صالح.')),
                        );
                        return;
                      }
                      int min = 0;
                      if (_prepaidEnabled) {
                        final int? parsed = int.tryParse(_prepaidCtrl.text.trim());
                        if (parsed == null || parsed <= 0) {
                          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                            const SnackBar(
                              content: Text('أدخل مدة دفع مسبق صالحة بالدقائق (> 0).'),
                            ),
                          );
                          return;
                        }
                        min = parsed;
                      }
                      widget.onStartSession(_selectedPricingTypeId, rate, min);
                    },
                    icon: AppIcons.build(AppIcons.play, size: 16, color: tokens.canvas),
                    label: const Text('بدء (Start)'),
                  )
                else ...<Widget>[
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: tokens.danger,
                      foregroundColor: Theme.of(context).colorScheme.onError,
                      minimumSize: const Size.fromHeight(44),
                    ),
                    onPressed: widget.onStopAndCheckout,
                    icon: AppIcons.build(
                      AppIcons.stop,
                      size: 16,
                      color: Theme.of(context).colorScheme.onError,
                    ),
                    label: const Text('إيقاف / محاسبة'),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: widget.onOpenTransferToRoom,
                          icon: AppIcons.build(AppIcons.transfer, size: 14),
                          label: const Text('نقل جلسة', style: TextStyle(fontSize: 12)),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: widget.onOpenTransferToLounge,
                          icon: AppIcons.build(AppIcons.loungeRegular, size: 14),
                          label: const Text('ترحيل للصالة', style: TextStyle(fontSize: 12)),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    Divider(color: tokens.borderSubtle, height: 1),
                    Container(
                      width: 68,
                      height: 3,
                      decoration: BoxDecoration(
                        color: tokens.accent,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: DesktopRoomOrdersCorner(
                    running: running,
                    menuItems: widget.menuItems,
                    orders: room.orders,
                    ordersTotalPiasters: room.ordersTotalPiasters,
                    onAddOrder: widget.onAddOrder,
                    onRemoveOrder: widget.onRemoveOrder,
                    onShowAllOrders: widget.onShowAllOrders,
                  ),
                ),
              ],
            ),
    );
  }
}
