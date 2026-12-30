import 'package:classico_pro/core/accounting/accounting_exception.dart';
import 'package:classico_pro/core/accounting/money.dart';

/// Fixed-point 4-decimal representation (`×10,000`) matching Postgres
/// `NUMERIC(14,4)` columns for exact ingredient quantities (`g`, `ml`, `pcs`)
/// and unit costs (`piasters / base_unit`).
final class ScaledQty implements Comparable<ScaledQty> {
  const ScaledQty.fromScaled(this.scaled);

  static const int scale = 10000;
  static final BigInt scaleBig = BigInt.from(scale);
  static const ScaledQty zero = ScaledQty.fromScaled(0);
  static const ScaledQty one = ScaledQty.fromScaled(scale);

  /// Integer value scaled by `10,000` (e.g., `10.5000 g` == `105000`).
  final int scaled;

  /// Parses a decimal string (Arabic-Indic digits & `٫` supported; rejects
  /// ambiguous European commas like `'12,5'`). Rounds half-up on 5th decimal.
  factory ScaledQty.parse(String raw) {
    final String clean = Money.normalizeArabicDigits(raw.trim());
    final RegExp pattern = RegExp(
      r'^(-?)(?:(\d{1,3}(?:,\d{3})+|\d+)(?:\.(\d*))?|\.(\d+))$',
    );
    final RegExpMatch? match = pattern.firstMatch(clean);
    if (match == null) {
      throw AccountingException('INVALID_QTY', 'الكمية غير صالحة: $raw');
    }
    final bool neg = match.group(1) == '-';
    final BigInt whole = BigInt.parse(
      (match.group(2) ?? '0').replaceAll(',', ''),
    );
    final String frac = match.group(3) ?? match.group(4) ?? '';

    BigInt absScaled = whole * scaleBig;
    if (frac.isNotEmpty) {
      final String firstFour = frac.length >= 4
          ? frac.substring(0, 4)
          : frac.padRight(4, '0');
      absScaled += BigInt.parse(firstFour);
      if (frac.length > 4 && frac.codeUnitAt(4) - 48 >= 5) {
        absScaled += BigInt.one;
      }
    }
    final BigInt signed = (neg && absScaled != BigInt.zero)
        ? -absScaled
        : absScaled;
    return ScaledQty.fromScaled(_checkedInt(signed));
  }

  factory ScaledQty.fromInt(int units) =>
      ScaledQty.fromScaled(_checkedInt(BigInt.from(units) * scaleBig));

  /// Formats strictly to 4 decimal places (`5000.0000`) for Supabase sync.
  String toDecimal4() {
    final bool neg = scaled < 0;
    final int absVal = scaled.abs();
    final int whole = absVal ~/ scale;
    final int frac = absVal % scale;
    return '${neg ? '-' : ''}$whole.${frac.toString().padLeft(4, '0')}';
  }

  static int computeTotalCostPiasters({
    required int qtyScaled,
    required int unitCostPiastersScaled,
  }) {
    final BigInt prod =
        BigInt.from(qtyScaled) * BigInt.from(unitCostPiastersScaled);
    return _checkedInt(Money.divRoundHalfUp(prod, scaleBig * scaleBig));
  }

  /// Computes Weighted Average Cost (WAC) in **scaled piasters per base unit**.
  /// Resets basis cleanly when [currentQtyScaled] `<= 0`.
  static int computeWeightedAverageCostScaled({
    required int currentQtyScaled,
    required int currentWacScaled,
    required int purchaseQtyScaled,
    required int purchaseTotalCostPiasters,
  }) {
    if (purchaseQtyScaled <= 0) {
      throw const AccountingException(
        'INVALID_PURCHASE_QTY',
        'كمية الشراء يجب أن تكون أكبر من صفر.',
      );
    }
    if (purchaseTotalCostPiasters < 0) {
      throw const AccountingException(
        'INVALID_PURCHASE_COST',
        'تكلفة الشراء لا يمكن أن تكون سالبة.',
      );
    }
    final BigInt incomingQty = BigInt.from(purchaseQtyScaled);
    final BigInt incomingCostValue =
        BigInt.from(purchaseTotalCostPiasters) * scaleBig * scaleBig;

    if (currentQtyScaled <= 0) {
      return _checkedInt(Money.divRoundHalfUp(incomingCostValue, incomingQty));
    }
    final BigInt existingQty = BigInt.from(currentQtyScaled);
    final BigInt existingCostValue =
        existingQty * BigInt.from(currentWacScaled);
    return _checkedInt(
      Money.divRoundHalfUp(
        existingCostValue + incomingCostValue,
        existingQty + incomingQty,
      ),
    );
  }

  /// Restores WAC when reversing a prior `purchase` movement accurately.
  static int reverseWeightedAverageCostScaled({
    required int currentQtyScaled,
    required int currentWacScaled,
    required int reversedPurchaseQtyScaled,
    required int reversedPurchaseTotalCostPiasters,
  }) {
    final int remainingQty = currentQtyScaled - reversedPurchaseQtyScaled;
    if (remainingQty <= 0) return 0;

    final BigInt currentValue =
        BigInt.from(currentQtyScaled) * BigInt.from(currentWacScaled);
    final BigInt reversedValue =
        BigInt.from(reversedPurchaseTotalCostPiasters) * scaleBig * scaleBig;
    final BigInt remainingValue = currentValue - reversedValue;
    if (remainingValue <= BigInt.zero) return 0;

    return _checkedInt(
      Money.divRoundHalfUp(remainingValue, BigInt.from(remainingQty)),
    );
  }

  static int scaleRecipeQty({
    required int recipeLineQtyScaled,
    required int orderQty,
    required int yieldQtyScaled,
    int multiplierScaled = scale,
  }) {
    if (recipeLineQtyScaled < 0 ||
        orderQty <= 0 ||
        yieldQtyScaled <= 0 ||
        multiplierScaled <= 0) {
      throw const AccountingException(
        'INVALID_RECIPE_SCALE',
        'معامل الكمية أو الإنتاج غير صالح.',
      );
    }
    final BigInt num =
        BigInt.from(recipeLineQtyScaled) *
        BigInt.from(orderQty) *
        BigInt.from(multiplierScaled);
    return _checkedInt(Money.divRoundHalfUp(num, BigInt.from(yieldQtyScaled)));
  }

  static int _checkedInt(BigInt value) {
    if (!value.isValidInt) {
      throw const AccountingException('QTY_OVERFLOW', 'الكمية خارج النطاق.');
    }
    return value.toInt();
  }

  ScaledQty operator +(ScaledQty other) =>
      ScaledQty.fromScaled(_checkedInt(BigInt.from(scaled) + BigInt.from(other.scaled)));
  ScaledQty operator -(ScaledQty other) =>
      ScaledQty.fromScaled(_checkedInt(BigInt.from(scaled) - BigInt.from(other.scaled)));

  @override
  int compareTo(ScaledQty other) => scaled.compareTo(other.scaled);

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is ScaledQty && other.scaled == scaled);

  @override
  int get hashCode => scaled.hashCode;

  @override
  String toString() => toDecimal4();
}

/// Converts purchase units (`kg`, `mg`, `g`, `l`, `ml`, `pcs`, `dozen`, `pack`)
/// strictly into base inventory units (`g`, `ml`, `pcs`).
abstract final class UnitConverter {
  static int toBaseQtyScaled({
    required ScaledQty inputQty,
    required String inputUnit,
    required String baseUnit,
    int? packSize,
  }) {
    if (inputQty.scaled <= 0) {
      throw const AccountingException(
        'INVALID_QTY',
        'يجب أن تكون الكمية أكبر من صفر.',
      );
    }
    final String from = inputUnit.trim().toLowerCase();
    final String to = baseUnit.trim().toLowerCase();
    final BigInt val = BigInt.from(inputQty.scaled);

    switch (to) {
      case 'g':
        if (from == 'g') return val.toInt();
        if (from == 'kg') {
          return ScaledQty._checkedInt(val * BigInt.from(1000));
        }
        if (from == 'mg') {
          return ScaledQty._checkedInt(
            Money.divRoundHalfUp(val, BigInt.from(1000)),
          );
        }
        break;
      case 'ml':
        if (from == 'ml') return val.toInt();
        if (from == 'l' || from == 'liter') {
          return ScaledQty._checkedInt(val * BigInt.from(1000));
        }
        break;
      case 'pcs':
        if (from == 'pcs' || from == 'pc' || from == 'unit') {
          return val.toInt();
        }
        if (from == 'dozen') {
          return ScaledQty._checkedInt(val * BigInt.from(12));
        }
        if (from == 'pack' || from == 'carton' || from == 'box') {
          if (packSize == null || packSize <= 0) {
            throw const AccountingException(
              'INVALID_PACK_SIZE',
              'يجب تحديد عدد القطع داخل العبوة (أكبر من صفر).',
            );
          }
          return ScaledQty._checkedInt(val * BigInt.from(packSize));
        }
        break;
    }

    throw AccountingException(
      'UNIT_MISMATCH',
      'لا يمكن تحويل وحدة الشراء "$inputUnit" إلى الوحدة الأساسية "$baseUnit".',
    );
  }
}
