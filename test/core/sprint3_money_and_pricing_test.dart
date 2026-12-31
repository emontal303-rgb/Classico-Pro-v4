import 'package:classico_pro/core/accounting/accounting_exception.dart';
import 'package:classico_pro/core/accounting/business_clock.dart';
import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/accounting/room_pricing_calculator.dart';
import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Money (integer piasters)', () {
    test('parses EGP strings without binary float drift', () {
      expect(Money.parseEgp('19.99').piasters, 1999);
      expect(Money.parseEgp('0.1').piasters + Money.parseEgp('0.2').piasters, 30);
      expect(Money.parseEgp('1,250.5').piasters, 125050);
      expect(Money.parseEgp('١٢٣٫٤٥').piasters, 12345);
      expect(Money.parseEgp('-42.50').piasters, -4250);
      expect(Money.fromEgpDouble(19.99).piasters, 1999);
    });

    test('rounds half-up away from zero on exact ties', () {
      expect(Money.parseEgp('10.005').piasters, 1001);
      expect(Money.parseEgp('10.004').piasters, 1000);
      expect(Money.parseEgp('-10.005').piasters, -1001);
      expect(
        const Money.fromPiasters(100).multiplyRatio(1, 2).piasters,
        50,
      );
      expect(
        const Money.fromPiasters(101).multiplyRatio(1, 2).piasters,
        51,
      );
    });

    test('formats cleanly and rejects invalid inputs', () {
      expect(const Money.fromPiasters(123450).formatEgp(), '1,234.50 ج');
      expect(const Money.fromPiasters(-505).formatEgp(withCurrency: false), '-5.05');
      expect(
        () => Money.parseEgp('abc'),
        throwsA(isA<AccountingException>()),
      );
      expect(
        () => const Money.fromPiasters(100).multiplyRatio(1, 0),
        throwsA(isA<AccountingException>()),
      );
      // Strict grammar edge cases (leading/trailing dot, malformed commas/spaces)
      expect(Money.parseEgp('.5').piasters, 50);
      expect(Money.parseEgp('10.').piasters, 1000);
      expect(() => Money.parseEgp('1,2,3'), throwsA(isA<AccountingException>()));
      expect(() => Money.parseEgp('12 50'), throwsA(isA<AccountingException>()));
      expect(() => Money.parseEgp('- 50'), throwsA(isA<AccountingException>()));
      expect(() => Money.fromEgpDouble(9.5e13), throwsA(isA<AccountingException>()));
      // ScaledQty rejects ambiguous comma decimal and parses Arabic-Indic digits
      expect(ScaledQty.parse('١٢٫٥').scaled, 125000);
      expect(() => ScaledQty.parse('12,5'), throwsA(isA<AccountingException>()));
      expect(
        () => LedgerAccountCodes.assetAccountForPaymentMethod('crypto'),
        throwsA(
          isA<AccountingException>().having(
            (AccountingException e) => e.code,
            'code',
            'INVALID_PAYMENT_METHOD',
          ),
        ),
      );
    });
  });

  group('BusinessClock (Africa/Cairo DST parity)', () {
    test('maps post-midnight UTC instants accurately for winter (+2) and DST (+3)', () {
      // Winter (Dec 27): 21:59 UTC = 23:59 Cairo; 22:00 UTC = 00:00 next day Cairo
      expect(
        BusinessClock.businessDateKey(DateTime.utc(2026, 12, 27, 21, 59)),
        '2026-12-27',
      );
      expect(
        BusinessClock.businessDateKey(DateTime.utc(2026, 12, 27, 22, 0)),
        '2026-12-28',
      );
      // Summer DST (July 15): 20:59 UTC = 23:59 Cairo; 21:00 UTC = 00:00 next day
      expect(
        BusinessClock.businessDateKey(DateTime.utc(2026, 7, 15, 20, 59)),
        '2026-07-15',
      );
      expect(
        BusinessClock.businessDateKey(DateTime.utc(2026, 7, 15, 21, 0)),
        '2026-07-16',
      );
    });
  });

  group('ScaledQty & UnitConverter (g/ml/pcs + WAC)', () {
    test('converts 5 kg coffee to 5000 g and computes exact WAC 0.36 EGP/g', () {
      final int addedBase = UnitConverter.toBaseQtyScaled(
        inputQty: ScaledQty.fromInt(5),
        inputUnit: 'kg',
        baseUnit: 'g',
      );
      expect(addedBase, 5000 * ScaledQty.scale);

      final int wacScaled = ScaledQty.computeWeightedAverageCostScaled(
        currentQtyScaled: 0,
        currentWacScaled: 0,
        purchaseQtyScaled: addedBase,
        purchaseTotalCostPiasters: 180000, // 1,800.00 EGP
      );
      // 36.0000 piasters/g = 0.36 EGP/g
      expect(wacScaled, 360000);

      // 10 g Turkish coffee = 360 piasters (3.60 EGP)
      final int cupCoffeeCost = ScaledQty.computeTotalCostPiasters(
        qtyScaled: 10 * ScaledQty.scale,
        unitCostPiastersScaled: wacScaled,
      );
      expect(cupCoffeeCost, 360);
    });

    test('resets WAC basis cleanly when existing stock is negative', () {
      final int wacScaled = ScaledQty.computeWeightedAverageCostScaled(
        currentQtyScaled: -200 * ScaledQty.scale,
        currentWacScaled: 100000,
        purchaseQtyScaled: 1000 * ScaledQty.scale,
        purchaseTotalCostPiasters: 50000,
      );
      expect(wacScaled, 500000); // 50 piasters / unit
    });

    test('handles volume/count conversions and blocks unit mismatches', () {
      expect(
        UnitConverter.toBaseQtyScaled(
          inputQty: ScaledQty.parse('2.5'),
          inputUnit: 'l',
          baseUnit: 'ml',
        ),
        2500 * ScaledQty.scale,
      );
      expect(
        UnitConverter.toBaseQtyScaled(
          inputQty: ScaledQty.fromInt(2),
          inputUnit: 'dozen',
          baseUnit: 'pcs',
        ),
        24 * ScaledQty.scale,
      );
      expect(
        UnitConverter.toBaseQtyScaled(
          inputQty: ScaledQty.fromInt(3),
          inputUnit: 'pack',
          baseUnit: 'pcs',
          packSize: 24,
        ),
        72 * ScaledQty.scale,
      );
      expect(
        () => UnitConverter.toBaseQtyScaled(
          inputQty: ScaledQty.fromInt(1),
          inputUnit: 'kg',
          baseUnit: 'ml',
        ),
        throwsA(
          isA<AccountingException>().having(
            (AccountingException e) => e.code,
            'code',
            'UNIT_MISMATCH',
          ),
        ),
      );
    });
  });

  group('RoomPricingCalculator (exact legacy formula)', () {
    final DateTime baseStart = DateTime.utc(2026, 12, 27, 10, 0, 0);

    test('matches exact half-up integer piaster time formula', () {
      expect(
        RoomPricingCalculator.computeTimeCostPiasters(
          usedSeconds: 0,
          hourlyRatePiasters: 5000,
        ),
        0,
      );
      expect(
        RoomPricingCalculator.computeTimeCostPiasters(
          usedSeconds: 1800,
          hourlyRatePiasters: 5000,
        ),
        2500,
      );
      expect(
        RoomPricingCalculator.computeTimeCostPiasters(
          usedSeconds: 3600,
          hourlyRatePiasters: 5000,
        ),
        5000,
      );
      // Half-up boundary at exactly +1800 numerator remainder.
      expect(
        RoomPricingCalculator.computeTimeCostPiasters(
          usedSeconds: 1,
          hourlyRatePiasters: 1800,
        ),
        1,
      );
      expect(
        RoomPricingCalculator.computeTimeCostPiasters(
          usedSeconds: 1,
          hourlyRatePiasters: 1799,
        ),
        0,
      );
      // Legacy 1899-hour forgotten session never overflows.
      expect(
        RoomPricingCalculator.computeTimeCostPiasters(
          usedSeconds: 1899 * 3600,
          hourlyRatePiasters: 8000,
        ),
        1899 * 8000,
      );
    });

    test('flags prepaid <300s warning, expiry, >12h warning, and running lock', () {
      final RoomTimeSnapshot atBoundary = RoomPricingCalculator.evaluate(
        startTimeUtc: baseStart,
        nowUtc: baseStart.add(const Duration(seconds: 300)),
        hourlyRatePiasters: 5000,
        prepaidSeconds: 600,
      );
      expect(atBoundary.remainingSeconds, 300);
      expect(atBoundary.isPrepaidLowWarning, isFalse);

      final RoomTimeSnapshot lowWarn = RoomPricingCalculator.evaluate(
        startTimeUtc: baseStart,
        nowUtc: baseStart.add(const Duration(seconds: 301)),
        hourlyRatePiasters: 5000,
        prepaidSeconds: 600,
      );
      expect(lowWarn.remainingSeconds, 299);
      expect(lowWarn.isPrepaidLowWarning, isTrue);

      final RoomTimeSnapshot expired = RoomPricingCalculator.evaluate(
        startTimeUtc: baseStart,
        nowUtc: baseStart.add(const Duration(seconds: 700)),
        hourlyRatePiasters: 5000,
        prepaidSeconds: 600,
      );
      expect(expired.remainingSeconds, 0);
      expect(expired.isPrepaidExpired, isTrue);
      expect(expired.isPrepaidLowWarning, isFalse);

      final RoomTimeSnapshot longSnap = RoomPricingCalculator.evaluate(
        startTimeUtc: baseStart,
        nowUtc: baseStart.add(const Duration(hours: 12, seconds: 1)),
        hourlyRatePiasters: 5000,
      );
      expect(longSnap.isLongSessionWarning, isTrue);

      // Clock skew before start clamps elapsed to 0.
      final RoomTimeSnapshot skewed = RoomPricingCalculator.evaluate(
        startTimeUtc: baseStart,
        nowUtc: baseStart.subtract(const Duration(minutes: 5)),
        hourlyRatePiasters: 5000,
      );
      expect(skewed.usedSeconds, 0);
      expect(skewed.timeCostPiasters, 0);

      expect(
        () => RoomPricingCalculator.assertCanModifyRateOrPrepaid('running'),
        throwsA(
          isA<AccountingException>().having(
            (AccountingException e) => e.code,
            'code',
            'SESSION_RUNNING_LOCKED',
          ),
        ),
      );
      expect(
        () => RoomPricingCalculator.assertCanModifyRateOrPrepaid('closed'),
        returnsNormally,
      );
      expect(RoomPricingCalculator.formatDuration(3661), '01:01:01');
    });
  });
}
