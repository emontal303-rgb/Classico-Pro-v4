import 'dart:math' as math;

/// Drift severity bands matching `docs/FEATURE_AUDIT_V3.md` §15
/// (fixes legacy typo `مقلوب` -> `مقبول`).
enum DriftHealth {
  healthy('سليم'),
  acceptable('مقبول'),
  needsService('يحتاج صيانة');

  const DriftHealth(this.labelAr);
  final String labelAr;

  /// Evaluates normalized radial drift magnitude (`0.0..1.0`).
  /// `< 8%` سليم | `8–<18%` مقبول | `>= 18%` يحتاج صيانة.
  static DriftHealth classify(double magnitude) {
    final double pct = magnitude.abs() * 100.0;
    if (pct < 8.0) return DriftHealth.healthy;
    if (pct < 18.0) return DriftHealth.acceptable;
    return DriftHealth.needsService;
  }
}

/// Real hardware battery reading (never simulated!).
class RealBatteryTelemetry {
  const RealBatteryTelemetry({
    required this.isAvailable,
    this.levelLabel = 'غير متوفر',
    this.typeLabel = 'غير معروف',
    this.reportedPercent,
    this.source = 'none',
  });

  /// Whether the active hardware backend actually reported battery telemetry.
  final bool isAvailable;
  final String levelLabel;
  final String typeLabel;

  /// Discrete percentage derived strictly from hardware enum (`full=100`,
  /// `medium=65`, `low=25`, `empty=5`) — `null` for wired or unknown!
  final int? reportedPercent;

  /// `'xinput'` when read via Windows `XInputGetBatteryInformation`, else `'none'`.
  final String source;

  static const RealBatteryTelemetry unavailable = RealBatteryTelemetry(
    isAvailable: false,
    levelLabel: 'غير متوفر من الهاردوير',
    typeLabel: '—',
  );
}

/// 18 logical DualSense / standard button indices mapped for visualizer (LTR).
enum PadButtonId {
  cross(0, 'X / ✕'),
  circle(1, 'B / ○'),
  square(2, 'A / □'),
  triangle(3, 'Y / △'),
  l1(4, 'L1 / LB'),
  r1(5, 'R1 / RB'),
  l2(6, 'L2 / LT'),
  r2(7, 'R2 / RT'),
  share(8, 'Share'),
  options(9, 'Options'),
  l3(10, 'L3'),
  r3(11, 'R3'),
  dpadUp(12, 'D-Up'),
  dpadDown(13, 'D-Down'),
  dpadLeft(14, 'D-Left'),
  dpadRight(15, 'D-Right'),
  home(16, 'PS / Home'),
  touchpad(17, 'Touchpad');

  const PadButtonId(this.indexId, this.label);
  final int indexId;
  final String label;
}

/// Single step in the 14-step Guided Calibration Wizard.
class WizardStepDef {
  const WizardStepDef({
    required this.id,
    required this.instructionAr,
    this.button,
    this.axisCheck,
    this.triggerCheck,
  });

  final String id;
  final String instructionAr;
  final PadButtonId? button;

  /// `'left_stick'` or `'right_stick'` for real analog movement verification.
  final String? axisCheck;

  /// `'l2'` or `'r2'` for real analog trigger verification.
  final String? triggerCheck;
}

/// Exact 14-step wizard covering buttons, triggers, L3/R3 clicks & analog sticks.
const List<WizardStepDef> kGamepadWizardSteps = <WizardStepDef>[
  WizardStepDef(id: 'cross', instructionAr: 'اضغط زر (✕ / A)', button: PadButtonId.cross),
  WizardStepDef(id: 'circle', instructionAr: 'اضغط زر (○ / B)', button: PadButtonId.circle),
  WizardStepDef(id: 'square', instructionAr: 'اضغط زر (□ / X)', button: PadButtonId.square),
  WizardStepDef(id: 'triangle', instructionAr: 'اضغط زر (△ / Y)', button: PadButtonId.triangle),
  WizardStepDef(id: 'l1', instructionAr: 'اضغط الكتف الأيسر (L1 / LB)', button: PadButtonId.l1),
  WizardStepDef(id: 'r1', instructionAr: 'اضغط الكتف الأيمن (R1 / RB)', button: PadButtonId.r1),
  WizardStepDef(id: 'l2', instructionAr: 'اسحب الزناد الأيسر (L2 / LT) بالكامل', triggerCheck: 'l2'),
  WizardStepDef(id: 'r2', instructionAr: 'اسحب الزناد الأيمن (R2 / RT) بالكامل', triggerCheck: 'r2'),
  WizardStepDef(id: 'l3_click', instructionAr: 'اضغط عصا الأنالوج اليسرى (L3)', button: PadButtonId.l3),
  WizardStepDef(id: 'r3_click', instructionAr: 'اضغط عصا الأنالوج اليمنى (R3)', button: PadButtonId.r3),
  WizardStepDef(id: 'left_stick', instructionAr: 'حرّك الأنالوج الأيسر (L3) لأقصى الأطراف', axisCheck: 'left_stick'),
  WizardStepDef(id: 'right_stick', instructionAr: 'حرّك الأنالوج الأيمن (R3) لأقصى الأطراف', axisCheck: 'right_stick'),
  WizardStepDef(id: 'dpad_up', instructionAr: 'اضغط الاتجاه العلوي (D-Pad Up)', button: PadButtonId.dpadUp),
  WizardStepDef(id: 'dpad_down', instructionAr: 'اضغط الاتجاه السفلي (D-Pad Down)', button: PadButtonId.dpadDown),
];

/// Computed scorecard result matching `docs/FEATURE_AUDIT_V3.md` §15:
/// Buttons `40%` + L3 `15%` + R3 `15%` + real Battery `30%` (re-normalized
/// transparently when hardware battery telemetry is unavailable).
class GamepadScorecard {
  const GamepadScorecard({
    required this.testedAtUtc,
    required this.controllerName,
    required this.passedButtons,
    required this.totalButtons,
    required this.leftDriftPct,
    required this.rightDriftPct,
    required this.leftHealth,
    required this.rightHealth,
    required this.pollingHz,
    required this.battery,
    required this.overallScore,
    required this.skippedSteps,
  });

  final DateTime testedAtUtc;
  final String controllerName;
  final int passedButtons;
  final int totalButtons;
  final double leftDriftPct;
  final double rightDriftPct;
  final DriftHealth leftHealth;
  final DriftHealth rightHealth;
  final int pollingHz;
  final RealBatteryTelemetry battery;
  final int overallScore;
  final List<String> skippedSteps;

  String get ratingLabelAr {
    if (overallScore >= 90) return 'ممتازة';
    if (overallScore >= 70) return 'جيدة';
    return 'تحتاج صيانة';
  }

  static int computeOverallScore({
    required int passedButtons,
    required int totalButtons,
    required double leftDriftMagnitude,
    required double rightDriftMagnitude,
    required RealBatteryTelemetry battery,
  }) {
    final double btnScore = totalButtons == 0
        ? 0
        : (passedButtons / totalButtons) * 40.0;
    final double l3Score = _stickScore(leftDriftMagnitude) * 15.0;
    final double r3Score = _stickScore(rightDriftMagnitude) * 15.0;

    if (battery.isAvailable && battery.reportedPercent != null) {
      final double batScore = (battery.reportedPercent!.clamp(0, 100) / 100.0) * 30.0;
      return (btnScore + l3Score + r3Score + batScore).round().clamp(0, 100);
    }
    // Honest re-normalization over the 70 measured points (no fake battery!).
    return (((btnScore + l3Score + r3Score) / 70.0) * 100.0).round().clamp(0, 100);
  }

  static double _stickScore(double mag) {
    final double pct = mag.abs() * 100.0;
    if (pct < 8.0) return 1.0;
    if (pct < 18.0) return 0.65;
    return 0.2;
  }
}

/// Live immutable snapshot for Gamepad Tester screens.
class GamepadLiveState {
  const GamepadLiveState({
    this.connected = false,
    this.controllerId,
    this.controllerName = 'لا توجد ذراع متصلة',
    this.controllerOptions = const <String>[],
    this.pressedButtons = const <PadButtonId>{},
    this.leftX = 0.0,
    this.leftY = 0.0,
    this.rightX = 0.0,
    this.rightY = 0.0,
    this.l2Value = 0.0,
    this.r2Value = 0.0,
    this.maxLeftDrift = 0.0,
    this.maxRightDrift = 0.0,
    this.pollingHz = 0,
    this.rumbleIntensity = 0.8,
    this.isVibrating = false,
    this.rumbleSupported = false,
    this.battery = RealBatteryTelemetry.unavailable,
    this.wizardActive = false,
    this.wizardStepIndex = 0,
    this.wizardPassedSteps = const <String>{},
    this.wizardSkippedSteps = const <String>{},
    this.lastScorecard,
    this.statusMessage,
  });

  final bool connected;
  final String? controllerId;
  final String controllerName;
  final List<String> controllerOptions;
  final Set<PadButtonId> pressedButtons;
  final double leftX;
  final double leftY;
  final double rightX;
  final double rightY;
  final double l2Value;
  final double r2Value;
  final double maxLeftDrift;
  final double maxRightDrift;
  final int pollingHz;
  final double rumbleIntensity;
  final bool isVibrating;
  final bool rumbleSupported;
  final RealBatteryTelemetry battery;
  final bool wizardActive;
  final int wizardStepIndex;
  final Set<String> wizardPassedSteps;
  final Set<String> wizardSkippedSteps;
  final GamepadScorecard? lastScorecard;
  final String? statusMessage;

  double get currentLeftMagnitude =>
      math.sqrt(leftX * leftX + leftY * leftY).clamp(0.0, 1.0);
  double get currentRightMagnitude =>
      math.sqrt(rightX * rightX + rightY * rightY).clamp(0.0, 1.0);
  DriftHealth get leftHealth => DriftHealth.classify(maxLeftDrift);
  DriftHealth get rightHealth => DriftHealth.classify(maxRightDrift);

  WizardStepDef? get currentWizardStep =>
      wizardActive && wizardStepIndex < kGamepadWizardSteps.length
          ? kGamepadWizardSteps[wizardStepIndex]
          : null;

  GamepadLiveState copyWith({
    bool? connected,
    String? controllerId,
    String? controllerName,
    List<String>? controllerOptions,
    Set<PadButtonId>? pressedButtons,
    double? leftX,
    double? leftY,
    double? rightX,
    double? rightY,
    double? l2Value,
    double? r2Value,
    double? maxLeftDrift,
    double? maxRightDrift,
    int? pollingHz,
    double? rumbleIntensity,
    bool? isVibrating,
    bool? rumbleSupported,
    RealBatteryTelemetry? battery,
    bool? wizardActive,
    int? wizardStepIndex,
    Set<String>? wizardPassedSteps,
    Set<String>? wizardSkippedSteps,
    GamepadScorecard? lastScorecard,
    bool clearScorecard = false,
    String? statusMessage,
    bool clearMessage = false,
  }) {
    return GamepadLiveState(
      connected: connected ?? this.connected,
      controllerId: controllerId ?? this.controllerId,
      controllerName: controllerName ?? this.controllerName,
      controllerOptions: controllerOptions ?? this.controllerOptions,
      pressedButtons: pressedButtons ?? this.pressedButtons,
      leftX: leftX ?? this.leftX,
      leftY: leftY ?? this.leftY,
      rightX: rightX ?? this.rightX,
      rightY: rightY ?? this.rightY,
      l2Value: l2Value ?? this.l2Value,
      r2Value: r2Value ?? this.r2Value,
      maxLeftDrift: maxLeftDrift ?? this.maxLeftDrift,
      maxRightDrift: maxRightDrift ?? this.maxRightDrift,
      pollingHz: pollingHz ?? this.pollingHz,
      rumbleIntensity: rumbleIntensity ?? this.rumbleIntensity,
      isVibrating: isVibrating ?? this.isVibrating,
      rumbleSupported: rumbleSupported ?? this.rumbleSupported,
      battery: battery ?? this.battery,
      wizardActive: wizardActive ?? this.wizardActive,
      wizardStepIndex: wizardStepIndex ?? this.wizardStepIndex,
      wizardPassedSteps: wizardPassedSteps ?? this.wizardPassedSteps,
      wizardSkippedSteps: wizardSkippedSteps ?? this.wizardSkippedSteps,
      lastScorecard: clearScorecard ? null : (lastScorecard ?? this.lastScorecard),
      statusMessage: clearMessage ? null : (statusMessage ?? this.statusMessage),
    );
  }
}
