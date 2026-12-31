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
import 'package:classico_pro/presentation/mobile/tournaments/mobile_tournaments_sheet.dart';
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
                child: FilledButton.icon(
                  onPressed: () async {
                    final String name = await ref
                        .read(gamingRoomsProvider.notifier)
                        .nextAutoName('playstation');
                    await ref.read(gamingRoomsProvider.notifier).addDevice(
                      name: name,
                      category: 'playstation',
                    );
                  },
                  icon: AppIcons.build(AppIcons.add, size: 18, color: tokens.onAccent),
                  label: const Text('جهاز PS'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final String name = await ref
                        .read(gamingRoomsProvider.notifier)
                        .nextAutoName('billiard');
                    await ref.read(gamingRoomsProvider.notifier).addDevice(
                      name: name,
                      category: 'billiard',
                    );
                  },
                  icon: AppIcons.build(AppIcons.add, size: 18),
                  label: const Text('بلياردو'),
                ),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: tokens.warning, foregroundColor: tokens.onAccent),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const MobileTournamentsSheet()),
                  ),
                  icon: AppIcons.build(AppIcons.trophy, size: 18, color: tokens.onAccent),
                  label: const Text('البطولات'),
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
