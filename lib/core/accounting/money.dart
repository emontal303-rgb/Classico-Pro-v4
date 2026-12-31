import 'package:classico_pro/core/accounting/accounting_exception.dart';

/// Immutable monetary value object backed strictly by integer piasters (`×100`).
///
/// Zero floating-point arithmetic is used in storage, addition, subtraction,
/// parsing, or journal posting. `100 piasters == 1.00 ج.م`.
final class Money implements Comparable<Money> {
  const Money.fromPiasters(this.piasters);

  static const Money zero = Money.fromPiasters(0);

  /// Integer amount in piasters (Egyptian pounds × 100).
  /// Sign convention in double-entry `journal_lines`:
  /// - positive (`> 0`): Debit (مدين)
  /// - negative (`< 0`): Credit (دائن)
  final int piasters;

  /// Parses an EGP string without going through IEEE-754 `double`.
  ///
  /// - Supports optional leading `-`, Arabic-Indic digits (`٠..٩`, `۰..۹`),
  ///   Arabic decimal separator (`٫`), and valid thousands commas (`1,250.50`).
  /// - Supports `.5` and `10.`.
  /// - Rejects ambiguous inputs like `'1,2,3'`, `'12 50'`, or `'- 50'`.
  /// - Rounds strictly **half-up** (away from zero on exact `.005` tie).
  factory Money.parseEgp(String raw) {
    final String normalized = normalizeArabicDigits(raw.trim());
    if (normalized.isEmpty) {
      throw const AccountingException('INVALID_MONEY', 'قيمة المبلغ غير صالحة.');
    }

    // Strict grammar: optional `-`, digits (optionally properly comma-grouped),
    // optional decimal part. Rejects `'1,2,3'`, `'12 50'`, `'- 50'`.
    final RegExp pattern = RegExp(
      r'^(-?)(?:(\d{1,3}(?:,\d{3})+|\d+)(?:\.(\d*))?|\.(\d+))$',
    );
    final RegExpMatch? match = pattern.firstMatch(normalized);
    if (match == null) {
      throw AccountingException('INVALID_MONEY', 'تنسيق المبلغ غير صالح: $raw');
    }

    final bool isNegative = match.group(1) == '-';
    final String wholePart = (match.group(2) ?? '0').replaceAll(',', '');
    final String fracPart = match.group(3) ?? match.group(4) ?? '';

    BigInt piastersAbs = BigInt.parse(wholePart) * BigInt.from(100);
    if (fracPart.isNotEmpty) {
      final String firstTwo = fracPart.length >= 2
          ? fracPart.substring(0, 2)
          : fracPart.padRight(2, '0');
      piastersAbs += BigInt.parse(firstTwo);
      if (fracPart.length > 2 && fracPart.codeUnitAt(2) - 48 >= 5) {
        piastersAbs += BigInt.one;
      }
    }

    final BigInt signed =
        (isNegative && piastersAbs != BigInt.zero) ? -piastersAbs : piastersAbs;
    return Money.fromPiasters(_checkedInt(signed, 'MONEY_OVERFLOW'));
  }

  /// Converts a raw `double` using explicit half-up rounding to piasters.
  factory Money.fromEgpDouble(double value) {
    if (!value.isFinite) {
      throw const AccountingException('INVALID_MONEY', 'قيمة المبلغ غير محددة.');
    }
    if (value.abs() >= 9e13) {
      throw const AccountingException(
        'MONEY_OVERFLOW',
        'قيمة المبلغ تتجاوز الحد المسموح به.',
      );
    }
    return Money.parseEgp(value.toStringAsFixed(6));
  }

  bool get isZero => piasters == 0;
  bool get isPositive => piasters > 0;
  bool get isNegative => piasters < 0;

  Money operator +(Money other) =>
      Money.fromPiasters(_checkedInt(BigInt.from(piasters) + BigInt.from(other.piasters), 'MONEY_OVERFLOW'));
  Money operator -(Money other) =>
      Money.fromPiasters(_checkedInt(BigInt.from(piasters) - BigInt.from(other.piasters), 'MONEY_OVERFLOW'));
  Money operator -() =>
      Money.fromPiasters(_checkedInt(-BigInt.from(piasters), 'MONEY_OVERFLOW'));
  Money abs() => Money.fromPiasters(piasters.abs());

  Money multiplyInt(int factor) =>
      Money.fromPiasters(_checkedInt(BigInt.from(piasters) * BigInt.from(factor), 'MONEY_OVERFLOW'));

  /// Multiplies by rational `numerator / denominator` with exact half-up rounding.
  Money multiplyRatio(int numerator, int denominator) {
    if (denominator == 0) {
      throw const AccountingException(
        'DIVISION_BY_ZERO',
        'لا يمكن القسمة على صفر في الحساب المالي.',
      );
    }
    final BigInt num = BigInt.from(piasters) * BigInt.from(numerator);
    final BigInt den = BigInt.from(denominator);
    return Money.fromPiasters(_checkedInt(divRoundHalfUp(num, den), 'MONEY_OVERFLOW'));
  }

  String formatEgp({bool withCurrency = true}) {
    final bool neg = piasters < 0;
    final int absVal = piasters.abs();
    final int pounds = absVal ~/ 100;
    final int cents = absVal % 100;
    final String groupedPounds = _groupThousands(pounds.toString());
    final String core =
        '${neg ? '-' : ''}$groupedPounds.${cents.toString().padLeft(2, '0')}';
    return withCurrency ? '$core ج' : core;
  }

  static String _groupThousands(String digits) {
    final StringBuffer out = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      final int remaining = digits.length - i;
      if (i > 0 && remaining % 3 == 0) out.write(',');
      out.write(digits[i]);
    }
    return out.toString();
  }

  /// Exact half-up integer division (away from zero on exact ties).
  static BigInt divRoundHalfUp(BigInt numerator, BigInt denominator) {
    if (denominator == BigInt.zero) {
      throw const AccountingException('DIVISION_BY_ZERO', 'لا يمكن القسمة على صفر.');
    }
    final bool negativeResult =
        (numerator.isNegative != denominator.isNegative) &&
        numerator != BigInt.zero;
    final BigInt absNum = numerator.abs();
    final BigInt absDen = denominator.abs();
    final BigInt quotient = absNum ~/ absDen;
    final BigInt remainder = absNum % absDen;
    final BigInt rounded = (remainder * BigInt.two >= absDen)
        ? quotient + BigInt.one
        : quotient;
    return negativeResult ? -rounded : rounded;
  }

  /// Shared normalizer for Arabic-Indic digits (`٠..٩`, `۰..۹`) and `٫`/`٬`.
  static String normalizeArabicDigits(String input) {
    final StringBuffer out = StringBuffer();
    for (final int rune in input.runes) {
      if (rune >= 0x0660 && rune <= 0x0669) {
        out.writeCharCode(48 + (rune - 0x0660));
      } else if (rune >= 0x06F0 && rune <= 0x06F9) {
        out.writeCharCode(48 + (rune - 0x06F0));
      } else if (rune == 0x066B) {
        out.write('.');
      } else if (rune == 0x066C) {
        out.write(',');
      } else {
        out.writeCharCode(rune);
      }
    }
    return out.toString();
  }

  static int _checkedInt(BigInt value, String code) {
    if (!value.isValidInt) {
      throw AccountingException(code, 'القيمة الحسابية تتجاوز الحد المسموح به.');
    }
    return value.toInt();
  }

  @override
  int compareTo(Money other) => piasters.compareTo(other.piasters);

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is Money && other.piasters == piasters);

  @override
  int get hashCode => piasters.hashCode;

  @override
  String toString() => formatEgp();
}
