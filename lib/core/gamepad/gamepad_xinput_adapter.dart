import 'package:classico_pro/core/gamepad/gamepad_models.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:win32_gamepad/win32_gamepad.dart' as win;

/// Snapshot returned by a Windows XInput controller poll.
class XInputPollSnapshot {
  const XInputPollSnapshot({
    required this.slotIndex,
    required this.pressed,
    required this.lx,
    required this.ly,
    required this.rx,
    required this.ry,
    required this.l2,
    required this.r2,
    required this.battery,
  });

  final int slotIndex;
  final Set<PadButtonId> pressed;
  final double lx;
  final double ly;
  final double rx;
  final double ry;
  final double l2;
  final double r2;
  final RealBatteryTelemetry battery;
}

/// Platform-guarded Windows XInput adapter using `win32_gamepad`.
/// Reports honest hardware battery status (never simulated!).
abstract final class GamepadXInputAdapter {
  static bool get _isWindows => !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  static bool hasAnyConnected() {
    if (!_isWindows) return false;
    for (int i = 0; i < 4; i++) {
      try {
        if (win.Gamepad(i).isConnected) return true;
      } on Object {
        // Ignore unavailable slot.
      }
    }
    return false;
  }

  static XInputPollSnapshot? poll(int preferredSlot) {
    if (!_isWindows) return null;
    try {
      int slot = preferredSlot;
      if (!win.Gamepad(slot).isConnected) {
        slot = -1;
        for (int i = 0; i < 4; i++) {
          if (win.Gamepad(i).isConnected) {
            slot = i;
            break;
          }
        }
        if (slot == -1) return null;
      }
      final win.Gamepad pad = win.Gamepad(slot);
      final win.GamepadState st = pad.state;
      final RealBatteryTelemetry bat = _mapBattery(pad.gamepadBatteryInfo);

      final Set<PadButtonId> pressed = <PadButtonId>{
        if (st.buttonA) PadButtonId.cross,
        if (st.buttonB) PadButtonId.circle,
        if (st.buttonX) PadButtonId.square,
        if (st.buttonY) PadButtonId.triangle,
        if (st.leftShoulder) PadButtonId.l1,
        if (st.rightShoulder) PadButtonId.r1,
        if (st.leftTrigger > 30) PadButtonId.l2,
        if (st.rightTrigger > 30) PadButtonId.r2,
        if (st.buttonBack) PadButtonId.share,
        if (st.buttonStart) PadButtonId.options,
        if (st.leftThumb) PadButtonId.l3,
        if (st.rightThumb) PadButtonId.r3,
        if (st.dpadUp) PadButtonId.dpadUp,
        if (st.dpadDown) PadButtonId.dpadDown,
        if (st.dpadLeft) PadButtonId.dpadLeft,
        if (st.dpadRight) PadButtonId.dpadRight,
      };

      return XInputPollSnapshot(
        slotIndex: slot,
        pressed: pressed,
        lx: (st.leftThumbstickX / 32767.0).clamp(-1.0, 1.0),
        ly: (-st.leftThumbstickY / 32767.0).clamp(-1.0, 1.0),
        rx: (st.rightThumbstickX / 32767.0).clamp(-1.0, 1.0),
        ry: (-st.rightThumbstickY / 32767.0).clamp(-1.0, 1.0),
        l2: (st.leftTrigger / 255.0).clamp(0.0, 1.0),
        r2: (st.rightTrigger / 255.0).clamp(0.0, 1.0),
        battery: bat,
      );
    } on Object {
      return null;
    }
  }

  static void vibrate(int slot, int speed0to65535) {
    if (!_isWindows) return;
    final win.Gamepad pad = win.Gamepad(slot);
    if (!pad.isConnected) {
      throw StateError('لا توجد ذراع XInput متصلة.');
    }
    pad.vibrate(leftMotorSpeed: speed0to65535, rightMotorSpeed: speed0to65535);
  }

  static RealBatteryTelemetry _mapBattery(win.GamepadBatteryInfo info) {
    final String typeLabel = switch (info.batteryType) {
      win.GamepadBatteryType.wired => 'سلكي (USB)',
      win.GamepadBatteryType.alkaline => 'قلوية (Alkaline)',
      win.GamepadBatteryType.nickelMetalHydride => 'قابلة للشحن (NiMH)',
      win.GamepadBatteryType.disconnected => 'منفصلة',
      win.GamepadBatteryType.unknown => 'غير معروف',
    };
    if (info.batteryType == win.GamepadBatteryType.wired) {
      return RealBatteryTelemetry(
        isAvailable: false,
        levelLabel: 'متصل سلكياً (لا توجد بطارية)',
        typeLabel: typeLabel,
        source: 'xinput',
      );
    }
    final (String lbl, int? pct) = switch (info.batteryLevel) {
      win.GamepadBatteryLevel.full => ('ممتلئة', 100),
      win.GamepadBatteryLevel.medium => ('متوسطة', 65),
      win.GamepadBatteryLevel.low => ('منخفضة', 25),
      win.GamepadBatteryLevel.empty => ('فارغة', 5),
      win.GamepadBatteryLevel.unknown => ('غير متوفر', null),
    };
    return RealBatteryTelemetry(
      isAvailable: pct != null,
      levelLabel: lbl,
      typeLabel: typeLabel,
      reportedPercent: pct,
      source: 'xinput',
    );
  }
}
