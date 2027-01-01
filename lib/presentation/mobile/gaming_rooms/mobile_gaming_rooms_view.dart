import 'dart:async';

import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/gaming_rooms_controller.dart';
import 'package:classico_pro/core/operations/operations_providers.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/transfers/transfer_models.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/mobile/gaming_rooms/mobile_room_card.dart';
import 'package:classico_pro/presentation/mobile/gaming_rooms/mobile_room_sheets.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Touch-first Android Gaming Rooms view: ≥48dp cards with large tabular live
/// timers and 3 quick buttons (`+ طلب`, `إيقاف وحساب`, `ترحيل`).
class MobileGamingRoomsView extends ConsumerStatefulWidget {
  const MobileGamingRoomsView({super.key});

  @override
  ConsumerState<MobileGamingRoomsView> createState() =>
      _MobileGamingRoomsViewState();
}

class _MobileGamingRoomsViewState extends ConsumerState<MobileGamingRoomsView> {
  String _filterCategory = 'all';

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() => ref.read(gamingRoomsProvider.notifier).refresh());
  }

  Future<void> _addAuto(String category) async {
    final GamingRoomsController ctrl = ref.read(gamingRoomsProvider.notifier);
    final String name = await ctrl.nextAutoName(category);
    try {
      await ctrl.addDevice(name: name, category: category);
      if (mounted) {
        ref.read(toastProvider.notifier).success('تمت إضافة $name');
      }
    } on Exception catch (e) {
      if (mounted) ref.read(toastProvider.notifier).error('$e');
    }
  }

  Future<void> _openAddTableSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext ctx) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              minTileHeight: 54,
              leading: AppIcons.build(AppIcons.tablePool, size: 20),
              title: const Text('بلياردو'),
              onTap: () {
                Navigator.of(ctx).pop();
                unawaited(_addAuto('billiard'));
              },
            ),
            ListTile(
              minTileHeight: 54,
              leading: AppIcons.build(AppIcons.pingPong, size: 20),
              title: const Text('تنس طاولة'),
              onTap: () {
                Navigator.of(ctx).pop();
                unawaited(_addAuto('ping_pong'));
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAddOtherDialog() async {
    final TextEditingController ctrl = TextEditingController();
    final String? name = await showDialog<String>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('إضافة جهاز أو غرفة أخرى'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'الاسم',
            hintText: 'مثال: VIP Room',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              final String v = ctrl.text.trim();
              if (v.isNotEmpty) Navigator.of(ctx).pop(v);
            },
            child: const Text('إضافة'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name == null || name.isEmpty || !mounted) return;
    try {
      await ref.read(gamingRoomsProvider.notifier).addDevice(
        name: name,
        category: 'other',
      );
      if (mounted) {
        ref.read(toastProvider.notifier).success('تمت إضافة $name');
      }
    } on Exception catch (e) {
      if (mounted) ref.read(toastProvider.notifier).error('$e');
    }
  }

  Future<void> _openTransferSheet(GamingRoomVm room, GamingRoomsState st) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext ctx) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              minTileHeight: 54,
              leading: AppIcons.build(AppIcons.transfer, size: 20),
              title: const Text('ترحيل كامل إلى فاتورة صالة جديدة'),
              onTap: () async {
                Navigator.of(ctx).pop();
                try {
                  await ref.read(gamingRoomsProvider.notifier).transferToLounge(
                    sourceSessionId: room.runningSession!.id,
                    newTableLabel: 'ترحيل ${room.device.name}',
                    mode: RoomToLoungeMode.fullSessionClose,
                  );
                  if (mounted) {
                    ref.read(toastProvider.notifier).success('تم الترحيل للصالة.');
                  }
                } on Exception catch (e) {
                  if (mounted) ref.read(toastProvider.notifier).error('$e');
                }
              },
            ),
            if (st.idleRooms.isNotEmpty)
              ListTile(
                minTileHeight: 54,
                leading: AppIcons.build(AppIcons.monitoringRegular, size: 20),
                title: Text('نقل سريع إلى ${st.idleRooms.first.device.name}'),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  try {
                    await ref.read(gamingRoomsProvider.notifier).transferToDevice(
                      sourceSessionId: room.runningSession!.id,
                      targetDeviceId: st.idleRooms.first.device.id,
                    );
                    if (mounted) {
                      ref.read(toastProvider.notifier).success('تم نقل الجلسة.');
                    }
                  } on Exception catch (e) {
                    if (mounted) ref.read(toastProvider.notifier).error('$e');
                  }
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final MobileDesignSystem ms = MobileDesignSystem.of(context);
    final GamingRoomsState st = ref.watch(gamingRoomsProvider);
    final RoomTickerHub tickerHub = ref.watch(roomTickerHubProvider);

    final Set<String> presentCats = st.rooms
        .map((GamingRoomVm r) => r.device.category)
        .toSet();
    final bool showFilters = presentCats.length > 1;
    final String effectiveFilter =
        (showFilters && presentCats.contains(_filterCategory))
            ? _filterCategory
            : 'all';
    final List<GamingRoomVm> filtered = st.rooms
        .where(
          (GamingRoomVm r) =>
              effectiveFilter == 'all' || r.device.category == effectiveFilter,
        )
        .toList(growable: false);

    return RefreshIndicator(
      onRefresh: () => ref.read(gamingRoomsProvider.notifier).refresh(),
      child: ListView(
        padding: EdgeInsetsDirectional.all(ms.screenPadding),
        children: <Widget>[
          if (showFilters) ...<Widget>[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: <Widget>[
                  for (final (String key, String label) in const <(String, String)>[
                    ('all', 'الكل'),
                    ('playstation', 'بلايستيشن'),
                    ('billiard', 'بلياردو'),
                    ('ping_pong', 'تنس'),
                    ('other', 'أخرى'),
                  ])
                    if (key == 'all' || presentCats.contains(key))
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: ChoiceChip(
                          label: Text(label),
                          selected: effectiveFilter == key,
                          selectedColor: tokens.accentSoft,
                          onSelected: (_) =>
                              setState(() => _filterCategory = key),
                        ),
                      ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: <Widget>[
              Expanded(
                flex: 3,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                    ),
                    onPressed: () => unawaited(_addAuto('playstation')),
                    icon: AppIcons.build(
                      AppIcons.add,
                      size: 16,
                      color: tokens.onAccent,
                    ),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'جهاز PS',
                        maxLines: 1,
                        softWrap: false,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 4,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: tokens.purple,
                      foregroundColor: Theme.of(context).colorScheme.onSecondary,
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                    ),
                    onPressed: () => unawaited(_openAddTableSheet()),
                    icon: AppIcons.build(
                      AppIcons.add,
                      size: 16,
                      color: Theme.of(context).colorScheme.onSecondary,
                    ),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'إضافة ترابيزة',
                        maxLines: 1,
                        softWrap: false,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 3,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                    ),
                    onPressed: () => unawaited(_openAddOtherDialog()),
                    icon: AppIcons.build(
                      AppIcons.house,
                      size: 16,
                      color: tokens.textPrimary,
                    ),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'أخرى',
                        maxLines: 1,
                        softWrap: false,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(vertical: 48),
              child: Center(
                child: Text(
                  'لا توجد أجهزة في هذا القسم.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
              ),
            )
          else
            for (final GamingRoomVm room in filtered)
              Padding(
                padding: EdgeInsetsDirectional.only(bottom: ms.sectionGap - 2),
                child: MobileRoomCard(
                  room: room,
                  hub: tickerHub,
                  onStart: () => unawaited(
                    showMobileStartRoomSheet(
                      context,
                      ref,
                      room,
                      st.pricingTypes,
                    ),
                  ),
                  onAddOrder: () => unawaited(
                    showMobileRoomOrdersSheet(context, ref, room, st.menuItems),
                  ),
                  onCheckout: () => unawaited(
                    showMobileRoomCheckoutSheet(context, ref, room, st.customers),
                  ),
                  onTransfer: () => unawaited(_openTransferSheet(room, st)),
                  onDelete: () => unawaited(_deleteIdleRoom(room)),
                ),
              ),
        ],
      ),
    );
  }

  Future<void> _deleteIdleRoom(GamingRoomVm room) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('حذف الجهاز'),
        content: Text('هل تريد حذف «${room.device.name}»؟'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('حذف')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(gamingRoomsProvider.notifier).deleteIdleDevice(room.device.id);
      if (mounted) ref.read(toastProvider.notifier).success('تم حذف «${room.device.name}» بنجاح.');
    } on Exception catch (e) {
      if (mounted) ref.read(toastProvider.notifier).error('$e');
    }
  }
}
