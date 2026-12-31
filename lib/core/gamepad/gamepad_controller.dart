import 'dart:async';
import 'dart:math' as math;

import 'package:classico_pro/core/gamepad/gamepad_models.dart';
import 'package:classico_pro/core/gamepad/gamepad_xinput_adapter.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gamepads/gamepads.dart';

/// Cross-platform honest gamepad diagnostics controller:
/// - `gamepads` normalized event stream (Windows & Android)
/// - [GamepadXInputAdapter] real battery + dual-motor rumble (Windows only)
/// - Real rolling 1-second Polling Hz tracker
/// - Proper debounce on 14-step Guided Wizard & strict disposal (zero leaks!)
class GamepadControllerNotifier extends Notifier<GamepadLiveState> {
  StreamSubscription<NormalizedGamepadEvent>? _eventsSub;
  StreamSubscription<GamepadConnectionEvent>? _connSub;
  Timer? _pollTimer;
  Timer? _rumbleStopTimer;
  Timer? _hzTimer;
  final List<int> _eventTimestampsMs = <int>[];
  DateTime _lastWizardAdvanceUtc = DateTime.fromMillisecondsSinceEpoch(0);
  int _activeXInputSlot = 0;

  static bool get _isWindows => !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  @override
  GamepadLiveState build() {
    ref.onDispose(_disposeHardware);
    Future<void>.microtask(_initHardware);
    return GamepadLiveState(rumbleSupported: _isWindows);
  }

  Future<void> _initHardware() async {
    try {
      _eventsSub = Gamepads.normalizedEvents.listen(_onNormalizedEvent);
      _connSub = Gamepads.connectionEvents.listen((GamepadConnectionEvent _) {
        unawaited(refreshControllers());
      });
    } on Exception catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(statusMessage: 'تعذّر بدء قراءة الأذرع: $e');
    }
    _hzTimer = Timer.periodic(const Duration(milliseconds: 500), (Timer _) {
      if (!ref.mounted) return;
      final int nowMs = DateTime.now().millisecondsSinceEpoch;
      _eventTimestampsMs.removeWhere((int t) => nowMs - t > 1000);
      final int hz = _eventTimestampsMs.length;
      if (hz != state.pollingHz) state = state.copyWith(pollingHz: hz);
    });
    if (_isWindows) {
      _pollTimer = Timer.periodic(const Duration(milliseconds: 16), (Timer _) {
        if (!ref.mounted) return;
        final XInputPollSnapshot? snap = GamepadXInputAdapter.poll(_activeXInputSlot);
        if (snap == null) return;
        _activeXInputSlot = snap.slotIndex;
        final bool changed =
            snap.pressed.length != state.pressedButtons.length ||
            !snap.pressed.containsAll(state.pressedButtons) ||
            (snap.lx - state.leftX).abs() > 0.004 ||
            (snap.ly - state.leftY).abs() > 0.004 ||
            (snap.rx - state.rightX).abs() > 0.004 ||
            (snap.ry - state.rightY).abs() > 0.004 ||
            (snap.l2 - state.l2Value).abs() > 0.004 ||
            (snap.r2 - state.r2Value).abs() > 0.004 ||
            snap.battery.levelLabel != state.battery.levelLabel ||
            !state.connected;
        if (changed) {
          _eventTimestampsMs.add(DateTime.now().millisecondsSinceEpoch);
          _recordSample(
            pressed: snap.pressed, lx: snap.lx, ly: snap.ly,
            rx: snap.rx, ry: snap.ry, l2: snap.l2, r2: snap.r2,
            battery: snap.battery,
            controllerName: 'XInput Slot #${snap.slotIndex + 1}',
          );
        }
      });
    }
    await refreshControllers();
  }

  Future<void> refreshControllers() async {
    try {
      final List<GamepadController> list = await Gamepads.list();
      if (!ref.mounted) return;
      final List<String> names = list
          .map((GamepadController c) => '${c.name} (${c.id})')
          .toList(growable: false);
      final String? firstId = list.firstOrNull?.id;
      final String? firstName = list.firstOrNull?.name;
      for (final GamepadController c in list) {
        unawaited(c.dispose());
      }
      if (firstId != null && firstName != null) {
        state = state.copyWith(
          connected: true,
          controllerId: firstId,
          controllerName: firstName,
          controllerOptions: names,
          clearMessage: true,
        );
      } else if (!GamepadXInputAdapter.hasAnyConnected()) {
        state = state.copyWith(
          connected: false,
          controllerName: 'لا توجد ذراع متصلة',
          controllerOptions: const <String>[],
          battery: RealBatteryTelemetry.unavailable,
        );
      }
    } on Exception catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(statusMessage: 'خطأ تحديث قائمة الأذرع: $e');
    }
  }

  void _onNormalizedEvent(NormalizedGamepadEvent e) {
    if (!ref.mounted) return;
    _eventTimestampsMs.add(DateTime.now().millisecondsSinceEpoch);
    final Set<PadButtonId> pressed = Set<PadButtonId>.from(state.pressedButtons);
    double lx = state.leftX;
    double ly = state.leftY;
    double rx = state.rightX;
    double ry = state.rightY;
    double l2 = state.l2Value;
    double r2 = state.r2Value;

    if (e.button != null) {
      final PadButtonId? id = _mapButton(e.button!);
      if (id != null) {
        e.value > 0.5 ? pressed.add(id) : pressed.remove(id);
      }
    } else if (e.axis != null) {
      switch (e.axis!) {
        case GamepadAxis.leftStickX:
          lx = e.value.clamp(-1.0, 1.0);
        case GamepadAxis.leftStickY:
          ly = (-e.value).clamp(-1.0, 1.0);
        case GamepadAxis.rightStickX:
          rx = e.value.clamp(-1.0, 1.0);
        case GamepadAxis.rightStickY:
          ry = (-e.value).clamp(-1.0, 1.0);
        case GamepadAxis.leftTrigger:
          l2 = e.value.clamp(0.0, 1.0);
        case GamepadAxis.rightTrigger:
          r2 = e.value.clamp(0.0, 1.0);
      }
    }
    _recordSample(
      pressed: pressed,
      lx: lx,
      ly: ly,
      rx: rx,
      ry: ry,
      l2: l2,
      r2: r2,
      controllerName: state.connected ? state.controllerName : 'Gamepad ${e.gamepadId}',
    );
  }

  void _recordSample({
    required Set<PadButtonId> pressed,
    required double lx,
    required double ly,
    required double rx,
    required double ry,
    required double l2,
    required double r2,
    RealBatteryTelemetry? battery,
    String? controllerName,
  }) {
    // Pause drift peak capture during wizard stick-sweep steps so moving a healthy
    // stick through 0.08..0.349 never falsely flags `needsService`!
    final bool sweepingStick =
        state.wizardActive && state.currentWizardStep?.axisCheck != null;
    final double lMag = math.sqrt(lx * lx + ly * ly).clamp(0.0, 1.0);
    final double rMag = math.sqrt(rx * rx + ry * ry).clamp(0.0, 1.0);
    final double nextMaxL = (!sweepingStick && lMag < 0.35)
        ? math.max(state.maxLeftDrift, lMag)
        : state.maxLeftDrift;
    final double nextMaxR = (!sweepingStick && rMag < 0.35)
        ? math.max(state.maxRightDrift, rMag)
        : state.maxRightDrift;

    state = state.copyWith(
      connected: true,
      controllerName: controllerName ?? state.controllerName,
      pressedButtons: pressed,
      leftX: lx,
      leftY: ly,
      rightX: rx,
      rightY: ry,
      l2Value: l2,
      r2Value: r2,
      maxLeftDrift: nextMaxL,
      maxRightDrift: nextMaxR,
      battery: battery ?? state.battery,
    );
    if (state.wizardActive) _evaluateWizardStep();
  }

  void resetDriftMeasurements() =>
      state = state.copyWith(maxLeftDrift: 0.0, maxRightDrift: 0.0);

  void setRumbleIntensity(double value) =>
      state = state.copyWith(rumbleIntensity: value.clamp(0.0, 1.0));

  void triggerRumble({required int durationMs}) {
    if (!_isWindows) {
      state = state.copyWith(statusMessage: 'اختبار الاهتزاز (XInput) متاح على Windows فقط.');
      return;
    }
    _rumbleStopTimer?.cancel();
    final int speed = (state.rumbleIntensity.clamp(0.0, 1.0) * 65535).round();
    try {
      GamepadXInputAdapter.vibrate(_activeXInputSlot, speed);
      state = state.copyWith(isVibrating: true, clearMessage: true);
      _rumbleStopTimer = Timer(Duration(milliseconds: durationMs), () {
        if (!ref.mounted) return;
        try {
          GamepadXInputAdapter.vibrate(_activeXInputSlot, 0);
        } on Object {
          // Device unplugged mid-vibration.
        }
        state = state.copyWith(isVibrating: false);
      });
    } on Object catch (e) {
      state = state.copyWith(isVibrating: false, statusMessage: 'تعذّر الاهتزاز: $e');
    }
  }

  void startWizard() => state = state.copyWith(
    wizardActive: true,
    wizardStepIndex: 0,
    wizardPassedSteps: <String>{},
    wizardSkippedSteps: <String>{},
    clearScorecard: true,
  );

  void cancelWizard() => state = state.copyWith(wizardActive: false, wizardStepIndex: 0);

  void skipWizardStep() {
    final WizardStepDef? step = state.currentWizardStep;
    if (step == null) return;
    _advanceWizard(
      passed: state.wizardPassedSteps,
      skipped: Set<String>.from(state.wizardSkippedSteps)..add(step.id),
    );
  }

  void _evaluateWizardStep() {
    final WizardStepDef? step = state.currentWizardStep;
    if (step == null) return;
    if (DateTime.now().toUtc().difference(_lastWizardAdvanceUtc).inMilliseconds < 250) return;
    final bool hit = switch (step) {
      WizardStepDef(button: final PadButtonId b) => state.pressedButtons.contains(b),
      WizardStepDef(triggerCheck: 'l2') => state.l2Value >= 0.85,
      WizardStepDef(triggerCheck: 'r2') => state.r2Value >= 0.85,
      WizardStepDef(axisCheck: 'left_stick') => state.currentLeftMagnitude >= 0.75,
      WizardStepDef(axisCheck: 'right_stick') => state.currentRightMagnitude >= 0.75,
      _ => false,
    };
    if (!hit) return;
    _lastWizardAdvanceUtc = DateTime.now().toUtc();
    _advanceWizard(
      passed: Set<String>.from(state.wizardPassedSteps)..add(step.id),
      skipped: state.wizardSkippedSteps,
    );
  }

  void _advanceWizard({required Set<String> passed, required Set<String> skipped}) {
    final int next = state.wizardStepIndex + 1;
    if (next >= kGamepadWizardSteps.length) {
      final int score = GamepadScorecard.computeOverallScore(
        passedButtons: passed.length,
        totalButtons: kGamepadWizardSteps.length,
        leftDriftMagnitude: state.maxLeftDrift,
        rightDriftMagnitude: state.maxRightDrift,
        battery: state.battery,
      );
      state = state.copyWith(
        wizardActive: false,
        wizardStepIndex: 0,
        wizardPassedSteps: passed,
        wizardSkippedSteps: skipped,
        lastScorecard: GamepadScorecard(
          testedAtUtc: DateTime.now().toUtc(),
          controllerName: state.controllerName,
          passedButtons: passed.length,
          totalButtons: kGamepadWizardSteps.length,
          leftDriftPct: state.maxLeftDrift * 100.0,
          rightDriftPct: state.maxRightDrift * 100.0,
          leftHealth: state.leftHealth,
          rightHealth: state.rightHealth,
          pollingHz: state.pollingHz,
          battery: state.battery,
          overallScore: score,
          skippedSteps: skipped.toList(growable: false),
        ),
      );
    } else {
      state = state.copyWith(
        wizardStepIndex: next,
        wizardPassedSteps: passed,
        wizardSkippedSteps: skipped,
      );
    }
  }

  PadButtonId? _mapButton(GamepadButton b) => switch (b) {
    GamepadButton.a => PadButtonId.cross,
    GamepadButton.b => PadButtonId.circle,
    GamepadButton.x => PadButtonId.square,
    GamepadButton.y => PadButtonId.triangle,
    GamepadButton.leftBumper => PadButtonId.l1,
    GamepadButton.rightBumper => PadButtonId.r1,
    GamepadButton.leftTrigger => PadButtonId.l2,
    GamepadButton.rightTrigger => PadButtonId.r2,
    GamepadButton.back => PadButtonId.share,
    GamepadButton.start => PadButtonId.options,
    GamepadButton.home => PadButtonId.home,
    GamepadButton.leftStick => PadButtonId.l3,
    GamepadButton.rightStick => PadButtonId.r3,
    GamepadButton.dpadUp => PadButtonId.dpadUp,
    GamepadButton.dpadDown => PadButtonId.dpadDown,
    GamepadButton.dpadLeft => PadButtonId.dpadLeft,
    GamepadButton.dpadRight => PadButtonId.dpadRight,
    GamepadButton.touchpad => PadButtonId.touchpad,
  };

  void _disposeHardware() {
    _pollTimer?.cancel();
    _rumbleStopTimer?.cancel();
    _hzTimer?.cancel();
    unawaited(_eventsSub?.cancel());
    unawaited(_connSub?.cancel());
  }
}

final NotifierProvider<GamepadControllerNotifier, GamepadLiveState>
gamepadProvider =
    NotifierProvider.autoDispose<GamepadControllerNotifier, GamepadLiveState>(
      GamepadControllerNotifier.new,
    );
