import 'dart:math' as math;

import 'package:classico_pro/core/gamepad/gamepad_models.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:flutter/material.dart';

/// Interactive vector PlayStation DualSense / DualShock silhouette rendered
/// strictly in **LTR** with real-time glowing buttons, analog trigger pressure
/// bars, lightbar glow, and physically moving L3/R3 analog sticks.
class DesktopDualSenseVisualizer extends StatelessWidget {
  const DesktopDualSenseVisualizer({
    super.key,
    required this.state,
  });

  final GamepadLiveState state;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Semantics(
        label: 'مخطط ذراع التحكم التفاعلي',
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420, maxHeight: 262),
            child: AspectRatio(
              aspectRatio: 16 / 10,
              child: CustomPaint(
                painter: _DualSensePainter(
                  pressed: state.pressedButtons,
                  lx: state.leftX,
                  ly: state.leftY,
                  rx: state.rightX,
                  ry: state.rightY,
                  l2: state.l2Value,
                  r2: state.r2Value,
                  connected: state.connected,
                  tokens: t,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DualSensePainter extends CustomPainter {
  _DualSensePainter({
    required this.pressed,
    required this.lx,
    required this.ly,
    required this.rx,
    required this.ry,
    required this.l2,
    required this.r2,
    required this.connected,
    required this.tokens,
  });

  final Set<PadButtonId> pressed;
  final double lx;
  final double ly;
  final double rx;
  final double ry;
  final double l2;
  final double r2;
  final bool connected;
  final AppTokens tokens;

  bool _on(PadButtonId id) => pressed.contains(id);

  @override
  void paint(Canvas canvas, Size size) {
    final double sx = size.width / 520.0;
    final double sy = size.height / 325.0;
    canvas.save();
    canvas.scale(sx, sy);

    final Color accent = tokens.isDark ? tokens.accent : tokens.accentStrong;
    final Color bodyFill = tokens.surfaceElevated;
    final Color bodyStroke = connected
        ? accent.withValues(alpha: 0.65)
        : tokens.borderStrong;
    final Color gripFill = tokens.surfaceHeader;

    // 1. L2 / R2 analog trigger gauges behind shoulder
    _drawTrigger(canvas, const Rect.fromLTWH(82, 16, 68, 22), l2, _on(PadButtonId.l2), 'L2', accent);
    _drawTrigger(canvas, const Rect.fromLTWH(370, 16, 68, 22), r2, _on(PadButtonId.r2), 'R2', accent);

    // 2. L1 / R1 bumpers
    _drawBumper(canvas, const Rect.fromLTWH(76, 44, 80, 20), _on(PadButtonId.l1), 'L1', accent);
    _drawBumper(canvas, const Rect.fromLTWH(364, 44, 80, 20), _on(PadButtonId.r1), 'R1', accent);

    // 3. Ergonomic DualSense outer shell
    final Path shell = Path()
      ..moveTo(150, 62)
      ..lineTo(370, 62)
      ..cubicTo(422, 62, 460, 88, 476, 138)
      ..lineTo(500, 232)
      ..cubicTo(508, 276, 474, 308, 440, 298)
      ..cubicTo(418, 292, 404, 266, 386, 228)
      ..cubicTo(370, 198, 348, 194, 318, 206)
      ..cubicTo(286, 218, 234, 218, 202, 206)
      ..cubicTo(172, 194, 150, 198, 134, 228)
      ..cubicTo(116, 266, 102, 292, 80, 298)
      ..cubicTo(46, 308, 12, 276, 20, 232)
      ..lineTo(44, 138)
      ..cubicTo(60, 88, 98, 62, 150, 62)
      ..close();

    if (connected) {
      canvas.drawPath(
        shell,
        Paint()
          ..color = accent.withValues(alpha: 0.14)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
      );
    }
    canvas.drawPath(shell, Paint()..color = bodyFill);

    // Lower dark grip trim
    final Path gripLeft = Path()
      ..moveTo(110, 178)
      ..cubicTo(90, 212, 62, 260, 48, 286)
      ..cubicTo(24, 276, 16, 250, 22, 226)
      ..lineTo(44, 140)
      ..cubicTo(60, 156, 86, 170, 110, 178)
      ..close();
    final Path gripRight = Path()
      ..moveTo(410, 178)
      ..cubicTo(430, 212, 458, 260, 472, 286)
      ..cubicTo(496, 276, 504, 250, 498, 226)
      ..lineTo(476, 140)
      ..cubicTo(460, 156, 434, 170, 410, 178)
      ..close();
    canvas.drawPath(gripLeft, Paint()..color = gripFill.withValues(alpha: 0.72));
    canvas.drawPath(gripRight, Paint()..color = gripFill.withValues(alpha: 0.72));

    canvas.drawPath(
      shell,
      Paint()
        ..color = bodyStroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6,
    );

    // 4. Touchpad + glowing DualSense lightbar
    final RRect touchpad = RRect.fromRectAndCorners(
      const Rect.fromLTWH(180, 68, 160, 74),
      bottomLeft: const Radius.circular(18),
      bottomRight: const Radius.circular(18),
      topLeft: const Radius.circular(6),
      topRight: const Radius.circular(6),
    );
    final bool tpOn = _on(PadButtonId.touchpad);
    canvas.drawRRect(
      touchpad,
      Paint()..color = tpOn ? accent.withValues(alpha: 0.35) : tokens.canvas.withValues(alpha: 0.7),
    );
    canvas.drawRRect(
      touchpad,
      Paint()
        ..color = tpOn ? accent : (connected ? accent.withValues(alpha: 0.75) : tokens.borderStrong)
        ..style = PaintingStyle.stroke
        ..strokeWidth = tpOn ? 2.6 : 1.8,
    );

    // Lightbar strip under touchpad
    if (connected || tpOn) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(212, 134, 96, 4), const Radius.circular(2)),
        Paint()..color = accent,
      );
    }

    // 5. Share / Options pill buttons
    _drawPill(canvas, const Rect.fromLTWH(150, 78, 16, 28), _on(PadButtonId.share), accent);
    _drawPill(canvas, const Rect.fromLTWH(354, 78, 16, 28), _on(PadButtonId.options), accent);

    // 6. PS Home button
    final bool homeOn = _on(PadButtonId.home);
    const Offset homeCenter = Offset(260, 174);
    if (homeOn) {
      canvas.drawCircle(
        homeCenter,
        20,
        Paint()..color = accent.withValues(alpha: 0.35)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
    }
    canvas.drawCircle(homeCenter, 13, Paint()..color = homeOn ? accent : gripFill);
    canvas.drawCircle(
      homeCenter,
      13,
      Paint()..color = homeOn ? accent : tokens.borderStrong..style = PaintingStyle.stroke..strokeWidth = 1.6,
    );
    _drawText(canvas, 'PS', homeCenter, 9.5, homeOn ? tokens.onAccent : tokens.textSecondary, FontWeight.w800);

    // 7. D-Pad (Left)
    _drawDpad(canvas, const Offset(118, 132), accent);

    // 8. Face buttons (Right — iconic PlayStation colors!)
    const Offset face = Offset(402, 132);
    _drawFaceBtn(canvas, face + const Offset(0, -30), '△', tokens.success, _on(PadButtonId.triangle));
    _drawFaceBtn(canvas, face + const Offset(30, 0), '○', tokens.danger, _on(PadButtonId.circle));
    _drawFaceBtn(canvas, face + const Offset(0, 30), '✕', tokens.info, _on(PadButtonId.cross));
    _drawFaceBtn(canvas, face + const Offset(-30, 0), '□', tokens.purple, _on(PadButtonId.square));

    // 9. Physically moving L3 / R3 analog sticks
    _drawStick(canvas, const Offset(188, 174), lx, ly, _on(PadButtonId.l3), 'L3', accent);
    _drawStick(canvas, const Offset(332, 174), rx, ry, _on(PadButtonId.r3), 'R3', accent);

    canvas.restore();
  }

  void _drawTrigger(Canvas canvas, Rect rect, double val, bool active, String label, Color accent) {
    final double clamped = val.clamp(0.0, 1.0);
    final RRect rr = RRect.fromRectAndRadius(rect, const Radius.circular(8));
    canvas.drawRRect(rr, Paint()..color = tokens.surfaceHeader);
    if (clamped > 0.01 || active) {
      final double fillW = active ? rect.width : rect.width * clamped;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(rect.left, rect.top, fillW, rect.height), const Radius.circular(8)),
        Paint()..color = accent.withValues(alpha: 0.85),
      );
    }
    canvas.drawRRect(rr, Paint()..color = tokens.borderStrong..style = PaintingStyle.stroke..strokeWidth = 1.4);
    _drawText(
      canvas,
      '$label ${(clamped * 100).round()}%',
      rect.center,
      10,
      clamped > 0.45 || active ? tokens.onAccent : tokens.textSecondary,
      FontWeight.w800,
    );
  }

  void _drawBumper(Canvas canvas, Rect rect, bool active, String label, Color accent) {
    final RRect rr = RRect.fromRectAndRadius(rect, const Radius.circular(9));
    canvas.drawRRect(rr, Paint()..color = active ? accent : tokens.surfaceHeader);
    canvas.drawRRect(
      rr,
      Paint()..color = active ? accent : tokens.borderStrong..style = PaintingStyle.stroke..strokeWidth = 1.4,
    );
    _drawText(canvas, label, rect.center, 10, active ? tokens.onAccent : tokens.textSecondary, FontWeight.w800);
  }

  void _drawPill(Canvas canvas, Rect rect, bool active, Color accent) {
    final RRect rr = RRect.fromRectAndRadius(rect, const Radius.circular(8));
    canvas.drawRRect(rr, Paint()..color = active ? accent : tokens.canvas.withValues(alpha: 0.75));
    canvas.drawRRect(
      rr,
      Paint()..color = active ? accent : tokens.borderStrong..style = PaintingStyle.stroke..strokeWidth = 1.4,
    );
  }

  void _drawDpad(Canvas canvas, Offset center, Color accent) {
    void arm(Offset delta, bool active, String glyph) {
      final Rect r = Rect.fromCenter(center: center + delta, width: 26, height: 26);
      final RRect rr = RRect.fromRectAndRadius(r, const Radius.circular(7));
      canvas.drawRRect(rr, Paint()..color = active ? accent : tokens.canvas.withValues(alpha: 0.8));
      canvas.drawRRect(
        rr,
        Paint()..color = active ? accent : tokens.borderStrong..style = PaintingStyle.stroke..strokeWidth = 1.4,
      );
      _drawText(canvas, glyph, r.center, 11, active ? tokens.onAccent : tokens.textSecondary, FontWeight.w800);
    }

    arm(const Offset(0, -28), _on(PadButtonId.dpadUp), '▲');
    arm(const Offset(0, 28), _on(PadButtonId.dpadDown), '▼');
    arm(const Offset(-28, 0), _on(PadButtonId.dpadLeft), '◀');
    arm(const Offset(28, 0), _on(PadButtonId.dpadRight), '▶');
  }

  void _drawFaceBtn(Canvas canvas, Offset center, String symbol, Color color, bool active) {
    if (active) {
      canvas.drawCircle(
        center,
        19,
        Paint()..color = color.withValues(alpha: 0.45)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
    }
    canvas.drawCircle(center, 14, Paint()..color = active ? color : tokens.canvas.withValues(alpha: 0.85));
    canvas.drawCircle(
      center,
      14,
      Paint()..color = active ? color : color.withValues(alpha: 0.7)..style = PaintingStyle.stroke..strokeWidth = 2,
    );
    _drawText(canvas, symbol, center, 13, active ? tokens.canvas : color, FontWeight.w800);
  }

  void _drawStick(Canvas canvas, Offset well, double ax, double ay, bool clicked, String label, Color accent) {
    const double wellR = 29;
    canvas.drawCircle(well, wellR, Paint()..color = tokens.canvas.withValues(alpha: 0.85));
    canvas.drawCircle(
      well,
      wellR,
      Paint()..color = clicked ? accent : tokens.borderStrong..style = PaintingStyle.stroke..strokeWidth = clicked ? 2.4 : 1.6,
    );
    final double mag = math.sqrt(ax * ax + ay * ay);
    final double clampedMag = mag > 1.0 ? 1.0 : mag;
    final double angle = mag > 0.0001 ? math.atan2(ay, ax) : 0.0;
    final Offset knob = well + Offset(math.cos(angle) * clampedMag * 12, math.sin(angle) * clampedMag * 12);
    canvas.drawCircle(knob, 16, Paint()..color = clicked ? accent : tokens.surfaceHeader);
    canvas.drawCircle(
      knob,
      16,
      Paint()..color = clicked ? accent : tokens.borderStrong..style = PaintingStyle.stroke..strokeWidth = 1.6,
    );
    _drawText(canvas, label, knob, 9.5, clicked ? tokens.onAccent : tokens.textSecondary, FontWeight.w800);
  }

  void _drawText(Canvas canvas, String text, Offset center, double size, Color color, FontWeight weight) {
    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontSize: size, color: color, fontWeight: weight, height: 1),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _DualSensePainter old) =>
      old.pressed != pressed ||
      old.lx != lx ||
      old.ly != ly ||
      old.rx != rx ||
      old.ry != ry ||
      old.l2 != l2 ||
      old.r2 != r2 ||
      old.connected != connected ||
      old.tokens != tokens;
}
