import 'dart:io';
import 'dart:typed_data';

import 'package:classico_pro/core/gamepad/gamepad_models.dart';
import 'package:classico_pro/core/gamepad/gamepad_pdf_builder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

void main() {
  test('Drift classification matches 8%/18% thresholds with fixed Arabic label مقبول', () {
    expect(DriftHealth.classify(0.03), DriftHealth.healthy);
    expect(DriftHealth.classify(0.079).labelAr, 'سليم');
    expect(DriftHealth.classify(0.08), DriftHealth.acceptable);
    expect(DriftHealth.classify(0.14).labelAr, 'مقبول'); // fixed from مقلوب!
    expect(DriftHealth.classify(0.18), DriftHealth.needsService);
    expect(DriftHealth.classify(0.45).labelAr, 'يحتاج صيانة');
  });

  test('Scorecard formula respects 40/15/15/30 and re-normalizes honestly when battery unavailable', () {
    final int withBat = GamepadScorecard.computeOverallScore(
      passedButtons: 14,
      totalButtons: 14,
      leftDriftMagnitude: 0.02,
      rightDriftMagnitude: 0.03,
      battery: const RealBatteryTelemetry(
        isAvailable: true,
        reportedPercent: 100,
        source: 'xinput',
      ),
    );
    expect(withBat, 100);

    final int noBat = GamepadScorecard.computeOverallScore(
      passedButtons: 14,
      totalButtons: 14,
      leftDriftMagnitude: 0.02,
      rightDriftMagnitude: 0.03,
      battery: RealBatteryTelemetry.unavailable,
    );
    expect(noBat, 100);

    final int worn = GamepadScorecard.computeOverallScore(
      passedButtons: 7,
      totalButtons: 14,
      leftDriftMagnitude: 0.25,
      rightDriftMagnitude: 0.25,
      battery: const RealBatteryTelemetry(
        isAvailable: true,
        reportedPercent: 25,
        source: 'xinput',
      ),
    );
    expect(worn, lessThan(70));
  });

  test('Wizard defines exactly 14 steps incl. triggers and real analog sticks', () {
    expect(kGamepadWizardSteps.length, 14);
    expect(kGamepadWizardSteps.any((s) => s.triggerCheck == 'l2'), isTrue);
    expect(kGamepadWizardSteps.any((s) => s.triggerCheck == 'r2'), isTrue);
    expect(kGamepadWizardSteps.any((s) => s.axisCheck == 'left_stick'), isTrue);
    expect(kGamepadWizardSteps.any((s) => s.axisCheck == 'right_stick'), isTrue);
  });

  test('B&W Gamepad PDF certificate generates valid PDF bytes', () async {
    final GamepadScorecard card = GamepadScorecard(
      testedAtUtc: DateTime.utc(2026, 12, 29, 20),
      controllerName: 'XInput Slot #1',
      passedButtons: 14,
      totalButtons: 14,
      leftDriftPct: 3.2,
      rightDriftPct: 9.5,
      leftHealth: DriftHealth.healthy,
      rightHealth: DriftHealth.acceptable,
      pollingHz: 125,
      battery: RealBatteryTelemetry.unavailable,
      overallScore: 93,
      skippedSteps: const <String>[],
    );
    final pw.Font regularFont = pw.Font.ttf(
      ByteData.sublistView(File('assets/fonts/Cairo-Regular.ttf').readAsBytesSync()),
    );
    final pw.Font boldFont = pw.Font.ttf(
      ByteData.sublistView(File('assets/fonts/Cairo-Bold.ttf').readAsBytesSync()),
    );
    final Uint8List bytes = await GamepadPdfBuilder.buildCertificatePdf(
      businessName: 'Classico Test',
      card: card,
      regularFontOverride: regularFont,
      boldFontOverride: boldFont,
    );
    expect(bytes.length, greaterThan(500));
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });
}
