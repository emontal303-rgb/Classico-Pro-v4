import 'package:classico_pro/core/gamepad/gamepad_models.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:flutter/material.dart';

/// Analog Stick Drift radar with exact `8%` (healthy) and `18%` (service) rings.
class DesktopStickRadar extends StatelessWidget {
  const DesktopStickRadar({
    super.key,
    required this.label,
    required this.x,
    required this.y,
    required this.maxDrift,
    required this.health,
  });

  final String label;
  final double x;
  final double y;
  final double maxDrift;
  final DriftHealth health;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    final Color statusColor = switch (health) {
      DriftHealth.healthy => t.success,
      DriftHealth.acceptable => t.warning,
      DriftHealth.needsService => t.danger,
    };

    return MergeSemantics(
      child: Semantics(
        label: '$label: انحراف ${(maxDrift * 100).toStringAsFixed(1)} بالمئة، الحالة ${health.labelAr}',
        child: Column(
          children: <Widget>[
            Directionality(
              textDirection: TextDirection.ltr,
              child: SizedBox(
                width: 120,
                height: 120,
                child: CustomPaint(
                  painter: _RadarPainter(
                    x: x,
                    y: y,
                    bg: t.surfaceElevated,
                    grid: t.borderStrong,
                    healthyColor: t.success,
                    warnColor: t.warning,
                    dotColor: statusColor,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(label, style: Theme.of(context).textTheme.labelMedium),
            Text(
              '${(maxDrift * 100).toStringAsFixed(1)}% · ${health.labelAr}',
              style: AppTypography.tabular(
                TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: statusColor),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  _RadarPainter({
    required this.x,
    required this.y,
    required this.bg,
    required this.grid,
    required this.healthyColor,
    required this.warnColor,
    required this.dotColor,
  });

  final double x;
  final double y;
  final Color bg;
  final Color grid;
  final Color healthyColor;
  final Color warnColor;
  final Color dotColor;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = Offset(size.width / 2, size.height / 2);
    final double r = size.width / 2 - 4;

    canvas.drawCircle(center, r, Paint()..color = bg);
    canvas.drawCircle(center, r, Paint()..color = grid..style = PaintingStyle.stroke..strokeWidth = 1.2);
    // Exact 18% warning threshold ring & 8% healthy threshold ring
    canvas.drawCircle(
      center,
      r * 0.18,
      Paint()..color = warnColor.withValues(alpha: 0.7)..style = PaintingStyle.stroke..strokeWidth = 1.2,
    );
    canvas.drawCircle(
      center,
      r * 0.08,
      Paint()..color = healthyColor.withValues(alpha: 0.85)..style = PaintingStyle.stroke..strokeWidth = 1.2,
    );
    // Crosshair
    final Paint axis = Paint()..color = grid.withValues(alpha: 0.5)..strokeWidth = 0.8;
    canvas.drawLine(Offset(center.dx - r, center.dy), Offset(center.dx + r, center.dy), axis);
    canvas.drawLine(Offset(center.dx, center.dy - r), Offset(center.dx, center.dy + r), axis);
    // Stick dot
    final Offset dot = Offset(
      center.dx + x.clamp(-1.0, 1.0) * r,
      center.dy + y.clamp(-1.0, 1.0) * r,
    );
    canvas.drawCircle(dot, 6, Paint()..color = dotColor);
  }

  @override
  bool shouldRepaint(covariant _RadarPainter old) =>
      old.x != x ||
      old.y != y ||
      old.bg != bg ||
      old.grid != grid ||
      old.healthyColor != healthyColor ||
      old.warnColor != warnColor ||
      old.dotColor != dotColor;
}
