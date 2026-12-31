import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/accounting/room_pricing_calculator.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/gaming_rooms_controller.dart';
import 'package:classico_pro/core/operations/operations_providers.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

/// Touch-first Android card for a single PlayStation / table / room device,
/// supporting `Start`, `Delete` (when idle), `+ Order`, `Stop & Checkout`,
/// and `Transfer`.
class MobileRoomCard extends StatelessWidget {
  const MobileRoomCard({
    super.key,
    required this.room,
    required this.hub,
    required this.onStart,
    required this.onAddOrder,
    required this.onCheckout,
    required this.onTransfer,
    required this.onDelete,
  });

  final GamingRoomVm room;
  final RoomTickerHub hub;
  final VoidCallback onStart;
  final VoidCallback onAddOrder;
  final VoidCallback onCheckout;
  final VoidCallback onTransfer;
  final VoidCallback onDelete;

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
                    Text(room.device.name, style: Theme.of(context).textTheme.titleMedium),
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
                    final int total = snap.timeCostPiasters + room.ordersTotalPiasters;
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
                                  : (snap.isPrepaidLowWarning || snap.isLongSessionWarning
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
                            ).copyWith(color: tokens.isDark ? tokens.accent : tokens.accentStrong),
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
            Row(
              children: <Widget>[
                Expanded(
                  child: SizedBox(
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
                  ),
                ),
                const SizedBox(width: 8),
                Tooltip(
                  message: 'حذف الجهاز',
                  child: SizedBox(
                    width: ms.minTouchTarget,
                    height: ms.minTouchTarget,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.zero,
                        side: BorderSide(color: tokens.danger.withValues(alpha: 0.55)),
                      ),
                      onPressed: onDelete,
                      child: AppIcons.build(AppIcons.delete, size: 20, color: tokens.danger),
                    ),
                  ),
                ),
              ],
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
