/// Authoritative business-day & Cairo timezone clock helper.
///
/// Storage rule: ALL timestamps in Drift & Postgres are stored strictly in
/// **UTC ISO-8601**. Reporting rollups (`daily_financial_summaries.summary_date`)
/// use **`Africa/Cairo`** local business date (with optional post-midnight
/// `shiftCutoffHour`, defaulting to `0`) so cafe sales between `00:00–02:00 AM`
/// Cairo never split onto the previous UTC date.
abstract final class BusinessClock {
  /// Returns the UTC offset in hours for `Africa/Cairo` at [utcInstant] under
  /// Egypt Law 24/2023 (DST UTC+3 from last Friday of April 00:00 local to last
  /// Thursday of October 24:00 local; UTC+2 otherwise).
  static int cairoOffsetHours(DateTime utcInstant) {
    final DateTime u = utcInstant.toUtc();
    final int year = u.year;
    final DateTime dstStartUtc = _lastWeekdayOfMonth(year, 4, DateTime.friday)
        .subtract(const Duration(hours: 2)); // 00:00 UTC+2 -> 22:00 prev day UTC
    final DateTime dstEndUtc = _lastWeekdayOfMonth(year, 10, DateTime.thursday)
        .add(const Duration(hours: 21)); // 24:00 UTC+3 == 21:00 UTC
    final bool isDst = !u.isBefore(dstStartUtc) && u.isBefore(dstEndUtc);
    return isDst ? 3 : 2;
  }

  /// Converts a UTC timestamp into `Africa/Cairo` wall-clock components.
  static DateTime toCairoWallTime(DateTime utcInstant) {
    final DateTime u = utcInstant.toUtc();
    final int offset = cairoOffsetHours(u);
    return u.add(Duration(hours: offset));
  }

  /// Returns the exact UTC instant corresponding to `00:00:00` in
  /// `Africa/Cairo` for the business day containing [utcInstant].
  static DateTime cairoDayStartUtc(DateTime utcInstant) {
    final DateTime u = utcInstant.toUtc();
    final int offset = cairoOffsetHours(u);
    final DateTime wall = u.add(Duration(hours: offset));
    return DateTime.utc(wall.year, wall.month, wall.day)
        .subtract(Duration(hours: offset));
  }

  /// Computes ISO business date `YYYY-MM-DD` for `daily_financial_summaries`.
  static String businessDateKey(
    DateTime instantUtc, {
    int shiftCutoffHour = 0,
  }) {
    final DateTime cairo = toCairoWallTime(instantUtc);
    final DateTime adjusted = shiftCutoffHour > 0
        ? cairo.subtract(Duration(hours: shiftCutoffHour))
        : cairo;
    return '${adjusted.year.toString().padLeft(4, '0')}-'
        '${adjusted.month.toString().padLeft(2, '0')}-'
        '${adjusted.day.toString().padLeft(2, '0')}';
  }

  static DateTime _lastWeekdayOfMonth(int year, int month, int weekday) {
    final DateTime lastDay = DateTime.utc(year, month + 1, 0);
    final int back = (lastDay.weekday - weekday + 7) % 7;
    return DateTime.utc(year, month, lastDay.day - back);
  }
}
