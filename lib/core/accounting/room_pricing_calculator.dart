import 'package:classico_pro/core/accounting/accounting_exception.dart';

/// Calculated snapshot of a running or closed gaming room session.
class RoomTimeSnapshot {
  const RoomTimeSnapshot({
    required this.usedSeconds,
    required this.timeCostPiasters,
    required this.remainingSeconds,
    required this.isPrepaid,
    required this.isPrepaidLowWarning,
    required this.isPrepaidExpired,
    required this.isLongSessionWarning,
  });

  final int usedSeconds;
  final int timeCostPiasters;
  final int remainingSeconds;
  final bool isPrepaid;
  final bool isPrepaidLowWarning;
  final bool isPrepaidExpired;
  final bool isLongSessionWarning;
}

/// Default dynamic pricing type blueprint seeded on fresh tenants.
class DefaultPricingTypeDef {
  const DefaultPricingTypeDef({
    required this.name,
    required this.hourlyRatePiasters,
    required this.category,
    required this.sortOrder,
  });

  final String name;
  final int hourlyRatePiasters;
  final String category;
  final int sortOrder;
}

/// Exact legacy room time & pricing calculator matching `AGENTS.md` §4:
/// - `usedSeconds = max(0, floor((nowUtc - startTimeUtc) / 1000))`
/// - `timeCostPiasters = ((usedSeconds * hourlyRatePiasters) + 1800) ~/ 3600`
/// - Prepaid warning `< 300s` (`> 0`), long session warning `> 12h` (`43,200s`)
/// - Locks `hourlyRate` and `prepaid` while session `status == 'running'`.
abstract final class RoomPricingCalculator {
  static const int prepaidWarningThresholdSeconds = 300;
  static const int longSessionThresholdSeconds = 12 * 3600;

  static const List<DefaultPricingTypeDef> defaultPricingTypes =
      <DefaultPricingTypeDef>[
        DefaultPricingTypeDef(
          name: 'PS4 Single',
          hourlyRatePiasters: 4000,
          category: 'playstation',
          sortOrder: 1,
        ),
        DefaultPricingTypeDef(
          name: 'PS4 Multi',
          hourlyRatePiasters: 5000,
          category: 'playstation',
          sortOrder: 2,
        ),
        DefaultPricingTypeDef(
          name: 'PS5 Single',
          hourlyRatePiasters: 6000,
          category: 'playstation',
          sortOrder: 3,
        ),
        DefaultPricingTypeDef(
          name: 'PS5 Multi',
          hourlyRatePiasters: 8000,
          category: 'playstation',
          sortOrder: 4,
        ),
        DefaultPricingTypeDef(
          name: 'بلياردو',
          hourlyRatePiasters: 5000,
          category: 'table',
          sortOrder: 5,
        ),
        DefaultPricingTypeDef(
          name: 'تنس طاولة',
          hourlyRatePiasters: 4000,
          category: 'table',
          sortOrder: 6,
        ),
      ];

  /// Computes elapsed seconds (clamped at 0 if clock skewed backwards).
  static int computeUsedSeconds({
    required DateTime startTimeUtc,
    required DateTime nowUtc,
  }) {
    final int diffMs =
        nowUtc.toUtc().millisecondsSinceEpoch -
        startTimeUtc.toUtc().millisecondsSinceEpoch;
    if (diffMs <= 0) return 0;
    return diffMs ~/ 1000;
  }

  /// Exact half-up integer formula using `BigInt` to guarantee zero overflow
  /// even for multi-month forgotten sessions (e.g., legacy `1899h`).
  static int computeTimeCostPiasters({
    required int usedSeconds,
    required int hourlyRatePiasters,
  }) {
    if (usedSeconds < 0) {
      throw const AccountingException(
        'INVALID_USED_SECONDS',
        'المدة المستخدمة لا يمكن أن تكون سالبة.',
      );
    }
    if (hourlyRatePiasters < 0) {
      throw const AccountingException(
        'INVALID_HOURLY_RATE',
        'سعر الساعة لا يمكن أن يكون سالباً.',
      );
    }
    if (usedSeconds == 0 || hourlyRatePiasters == 0) return 0;
    final BigInt product =
        BigInt.from(usedSeconds) * BigInt.from(hourlyRatePiasters);
    final BigInt result = (product + BigInt.from(1800)) ~/ BigInt.from(3600);
    if (!result.isValidInt) {
      throw const AccountingException(
        'MONEY_OVERFLOW',
        'تكلفة الوقت تتجاوز الحد المسموح به.',
      );
    }
    return result.toInt();
  }

  static RoomTimeSnapshot evaluate({
    required DateTime startTimeUtc,
    required DateTime nowUtc,
    required int hourlyRatePiasters,
    int prepaidSeconds = 0,
  }) {
    if (prepaidSeconds < 0) {
      throw const AccountingException(
        'INVALID_PREPAID',
        'مدة الدفع المسبق لا يمكن أن تكون سالبة.',
      );
    }
    final int used = computeUsedSeconds(
      startTimeUtc: startTimeUtc,
      nowUtc: nowUtc,
    );
    final int cost = computeTimeCostPiasters(
      usedSeconds: used,
      hourlyRatePiasters: hourlyRatePiasters,
    );
    final bool isPrepaid = prepaidSeconds > 0;
    final int remaining = isPrepaid
        ? (prepaidSeconds > used ? prepaidSeconds - used : 0)
        : 0;
    return RoomTimeSnapshot(
      usedSeconds: used,
      timeCostPiasters: cost,
      remainingSeconds: remaining,
      isPrepaid: isPrepaid,
      isPrepaidLowWarning:
          isPrepaid &&
          remaining > 0 &&
          remaining < prepaidWarningThresholdSeconds,
      isPrepaidExpired: isPrepaid && remaining == 0,
      isLongSessionWarning: used > longSessionThresholdSeconds,
    );
  }

  /// Guards against changing `hourlyRatePiasters` or `prepaidSeconds` on a
  /// running session (exact legacy protection rule).
  static void assertCanModifyRateOrPrepaid(String sessionStatus) {
    if (sessionStatus == 'running') {
      throw const AccountingException(
        'SESSION_RUNNING_LOCKED',
        'لا يمكن تعديل سعر الساعة أو الدفع المسبق أثناء تشغيل الجلسة.',
      );
    }
  }

  /// Formats seconds cleanly as `HH:MM:SS` (`tabularFigures` ready).
  static String formatDuration(int totalSeconds) {
    final int safe = totalSeconds < 0 ? 0 : totalSeconds;
    final int hours = safe ~/ 3600;
    final int minutes = (safe % 3600) ~/ 60;
    final int seconds = safe % 60;
    return '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }
}
