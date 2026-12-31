import 'dart:async';

import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/accounting/room_pricing_calculator.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/gaming_rooms_controller.dart';
import 'package:classico_pro/core/operations/operations_providers.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/transfers/transfer_models.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/mobile/gaming_rooms/mobile_room_sheets.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:classico_pro/presentation/mobile/tournaments/mobile_tournaments_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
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

    final List<GamingRoomVm> filtered = st.rooms
        .where(
          (GamingRoomVm r) =>
              _filterCategory == 'all' || r.device.category == _filterCategory,
        )
        .toList(growable: false);

    return RefreshIndicator(
      onRefresh: () => ref.read(gamingRoomsProvider.notifier).refresh(),
      child: ListView(
        padding: EdgeInsetsDirectional.all(ms.screenPadding),
        children: <Widget>[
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
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: _filterCategory == key,
                      selectedColor: tokens.accentSoft,
                      onSelected: (_) => setState(() => _filterCategory = key),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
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
                child: _MobileRoomCard(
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
                ),
              ),
        ],
      ),
    );
  }
}

class _MobileRoomCard extends StatelessWidget {
  const _MobileRoomCard({
    required this.room,
    required this.hub,
    required this.onStart,
    required this.onAddOrder,
    required this.onCheckout,
    required this.onTransfer,
  });

  final GamingRoomVm room;
  final RoomTickerHub hub;
  final VoidCallback onStart;
  final VoidCallback onAddOrder;
  final VoidCallback onCheckout;
  final VoidCallback onTransfer;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final MobileDesignSystem ms = MobileDesignSystem.of(context);
    final bool running = room.isRunning;

    return Container(
      padding: EdgeInsetsDirectional.all(ms.cardPadding),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(ms.cardRadius),
        border: Border.all(
          color: running ? tokens.accent.withValues(alpha: 0.65) : tokens.borderSubtle,
          width: running ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              AppIcons.build(
                running ? AppIcons.monitoringActive : AppIcons.monitoringRegular,
                size: 24,
                color: running ? tokens.accent : tokens.textSecondary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      room.device.name,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      running
                          ? (room.runningSession!.pricingTypeName.isNotEmpty
                                ? room.runningSession!.pricingTypeName
                                : 'قيد التشغيل')
                          : 'متاح · ${Money.fromPiasters(room.device.hourlyRatePiasters).formatEgp()}/س',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (running)
                ValueListenableBuilder<DateTime>(
                  valueListenable: hub.notifierFor(room.device.id),
                  builder: (BuildContext _, DateTime nowUtc, Widget? _) {
                    final RoomTimeSnapshot snap = room.snapshotAt(nowUtc);
                    final int total =
                        snap.timeCostPiasters + room.ordersTotalPiasters;
                    Widget timer = Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            RoomPricingCalculator.formatDuration(snap.usedSeconds),
                            style: AppTypography.tabular(
                              Theme.of(context).textTheme.titleLarge ??
                                  const TextStyle(fontSize: 18),
                            ).copyWith(
                              color: snap.isPrepaidExpired
                                  ? tokens.danger
                                  : (snap.isPrepaidLowWarning ||
                                            snap.isLongSessionWarning
                                        ? tokens.warning
                                        : tokens.textPrimary),
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            Money.fromPiasters(total).formatEgp(),
                            style: AppTypography.tabular(
                              Theme.of(context).textTheme.labelLarge ??
                                  const TextStyle(fontSize: 13),
                            ).copyWith(color: tokens.accent),
                          ),
                        ),
                      ],
                    );
                    if (snap.isPrepaidLowWarning || snap.isPrepaidExpired) {
                      timer = timer
                          .animate(onPlay: (c) => c.repeat(reverse: true))
                          .fade(begin: 1.0, end: 0.45, duration: 600.ms);
                    }
                    return timer;
                  },
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (!running)
            SizedBox(
              height: ms.minTouchTarget,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: tokens.success,
                  foregroundColor: tokens.canvas,
                ),
                onPressed: onStart,
                icon: AppIcons.build(AppIcons.play, size: 18, color: tokens.canvas),
                label: const Text('بدء الجلسة'),
              ),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                SizedBox(
                  height: ms.minTouchTarget,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: tokens.danger,
                      foregroundColor: Theme.of(context).colorScheme.onError,
                    ),
                    onPressed: onCheckout,
                    child: const Text('إيقاف وحساب'),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: SizedBox(
                        height: ms.minTouchTarget,
                        child: OutlinedButton(onPressed: onAddOrder, child: const Text('+ طلب')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SizedBox(
                        height: ms.minTouchTarget,
                        child: OutlinedButton(onPressed: onTransfer, child: const Text('ترحيل')),
                      ),
                    ),
                  ],
                ),
              ],
            ),
        ],
      ),
    );
  }
}
