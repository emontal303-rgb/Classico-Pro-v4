import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/accounting/room_pricing_calculator.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/gaming_rooms_controller.dart';
import 'package:classico_pro/core/operations/operations_providers.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

enum RoomTimerCellMode { elapsed, remaining, price }

class DesktopDeviceNameCell extends StatelessWidget {
  const DesktopDeviceNameCell({super.key, required this.room});
  final GamingRoomVm room;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final String? typeLabel = room.runningSession?.pricingTypeName;
    return Row(
      children: <Widget>[
        AppIcons.build(
          room.isRunning ? AppIcons.monitoringActive : AppIcons.monitoringRegular,
          size: 18,
          color: room.isRunning ? tokens.purple : tokens.textSecondary,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                room.device.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (typeLabel != null && typeLabel.isNotEmpty)
                Text(
                  typeLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class DesktopRoomStartTimeCell extends StatelessWidget {
  const DesktopRoomStartTimeCell({super.key, required this.room});
  final GamingRoomVm room;

  @override
  Widget build(BuildContext context) {
    final s = room.runningSession;
    if (s == null) return const Text('--:--');
    final DateTime local = s.startTimeUtc.toLocal();
    final int hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final String period = local.hour >= 12 ? 'PM' : 'AM';
    final String mm = local.minute.toString().padLeft(2, '0');
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Text(
        '$period ${hour12.toString().padLeft(2, '0')}:$mm',
        style: AppTypography.tabular(
          Theme.of(context).textTheme.bodySmall ?? const TextStyle(fontSize: 12),
        ),
      ),
    );
  }
}

class DesktopLiveRoomTimerCell extends StatelessWidget {
  const DesktopLiveRoomTimerCell({
    super.key,
    required this.room,
    required this.hub,
    required this.mode,
  });

  final GamingRoomVm room;
  final RoomTickerHub hub;
  final RoomTimerCellMode mode;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    if (!room.isRunning) {
      return Directionality(
        textDirection: TextDirection.ltr,
        child: Text(
          mode == RoomTimerCellMode.price ? '0.00' : '--:--:--',
          style: AppTypography.tabular(
            Theme.of(context).textTheme.bodySmall ?? const TextStyle(fontSize: 12),
          ).copyWith(color: tokens.textMuted),
        ),
      );
    }
    return ValueListenableBuilder<DateTime>(
      valueListenable: hub.notifierFor(room.device.id),
      builder: (BuildContext _, DateTime nowUtc, Widget? _) {
        final RoomTimeSnapshot snap = room.snapshotAt(nowUtc);
        if (mode == RoomTimerCellMode.elapsed) {
          return Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              RoomPricingCalculator.formatDuration(snap.usedSeconds),
              style: AppTypography.tabular(
                Theme.of(context).textTheme.bodyMedium ??
                    const TextStyle(fontSize: 13),
              ).copyWith(
                color: snap.isLongSessionWarning
                    ? tokens.warning
                    : tokens.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          );
        }
        if (mode == RoomTimerCellMode.remaining) {
          if (!snap.isPrepaid) {
            return const Directionality(
              textDirection: TextDirection.ltr,
              child: Text('--:--:--'),
            );
          }
          Widget label = Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              RoomPricingCalculator.formatDuration(snap.remainingSeconds),
              style: AppTypography.tabular(
                Theme.of(context).textTheme.bodyMedium ??
                    const TextStyle(fontSize: 13),
              ).copyWith(
                color: snap.isPrepaidExpired
                    ? tokens.danger
                    : (snap.isPrepaidLowWarning
                          ? tokens.warning
                          : tokens.textPrimary),
                fontWeight: FontWeight.w800,
              ),
            ),
          );
          if (snap.isPrepaidLowWarning || snap.isPrepaidExpired) {
            label = label
                .animate(onPlay: (c) => c.repeat(reverse: true))
                .fade(begin: 1.0, end: 0.4, duration: 600.ms);
          }
          return label;
        }
        final int total = snap.timeCostPiasters + room.ordersTotalPiasters;
        return Directionality(
          textDirection: TextDirection.ltr,
          child: Text(
            Money.fromPiasters(total).formatEgp(withCurrency: false),
            style: AppTypography.tabular(
              Theme.of(context).textTheme.bodyMedium ??
                  const TextStyle(fontSize: 13),
            ).copyWith(color: tokens.accent, fontWeight: FontWeight.w800),
          ),
        );
      },
    );
  }
}

class DesktopRoomStatusCell extends StatelessWidget {
  const DesktopRoomStatusCell({
    super.key,
    required this.room,
    required this.hub,
  });

  final GamingRoomVm room;
  final RoomTickerHub hub;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    if (!room.isRunning) {
      return Container(
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tokens.borderStrong),
        ),
        child: Text(
          'متاح',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: tokens.textSecondary,
          ),
        ),
      );
    }
    return ValueListenableBuilder<DateTime>(
      valueListenable: hub.notifierFor(room.device.id),
      builder: (BuildContext _, DateTime nowUtc, Widget? _) {
        final RoomTimeSnapshot snap = room.snapshotAt(nowUtc);
        final Color fg = snap.isPrepaidExpired
            ? tokens.danger
            : (snap.isLongSessionWarning || snap.isPrepaidLowWarning
                  ? tokens.warning
                  : tokens.success);
        final Color bg = snap.isPrepaidExpired
            ? tokens.dangerSoft
            : (snap.isLongSessionWarning || snap.isPrepaidLowWarning
                  ? tokens.warningSoft
                  : tokens.successSoft);
        final String text = snap.isPrepaidExpired
            ? 'انتهى الوقت'
            : (snap.isLongSessionWarning
                  ? 'جلسة +12س'
                  : (snap.isPrepaidLowWarning ? 'متبقي <5د' : 'قيد التشغيل'));
        return Container(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: fg.withValues(alpha: 0.7)),
          ),
          child: Text(
            text,
            maxLines: 1,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: fg,
              fontWeight: FontWeight.w800,
            ),
          ),
        );
      },
    );
  }
}
