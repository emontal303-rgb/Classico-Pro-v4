import 'package:classico_pro/core/gamepad/gamepad_models.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:flutter/material.dart';

/// Dark-Gold shareable PNG Scorecard panel for Gamepad Diagnostics.
/// Keeps a dedicated badge column so Arabic text NEVER overlaps the gold seal!
class DesktopGamepadScorecard extends StatelessWidget {
  const DesktopGamepadScorecard({
    super.key,
    required this.certKey,
    required this.businessName,
    required this.card,
    required this.onExportPng,
    required this.onPrintPdf,
  });

  final GlobalKey certKey;
  final String businessName;
  final GamepadScorecard card;
  final VoidCallback onExportPng;
  final VoidCallback onPrintPdf;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        RepaintBoundary(
          key: certKey,
          child: Container(
            padding: const EdgeInsetsDirectional.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: <Color>[Color(0xFF0B1120), Color(0xFF1A2332)],
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFF59E0B), width: 1.8),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        businessName,
                        style: const TextStyle(
                          color: Color(0xFFFBBF24),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'شهادة فحص الذراع: ${card.controllerName}',
                        style: const TextStyle(
                          color: Color(0xFFF8FAFC),
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'الخطوات: ${card.passedButtons}/${card.totalButtons} · '
                        'L3: ${card.leftDriftPct.toStringAsFixed(1)}% (${card.leftHealth.labelAr}) · '
                        'R3: ${card.rightDriftPct.toStringAsFixed(1)}% (${card.rightHealth.labelAr})',
                        style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Container(
                  padding: const EdgeInsetsDirectional.symmetric(horizontal: 18, vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0x26F59E0B),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFBBF24)),
                  ),
                  child: Column(
                    children: <Widget>[
                      Text(
                        '${card.overallScore}%',
                        style: const TextStyle(
                          color: Color(0xFFFBBF24),
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        card.ratingLabelAr,
                        style: const TextStyle(
                          color: Color(0xFFFDE68A),
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            OutlinedButton.icon(
              onPressed: onExportPng,
              icon: AppIcons.build(AppIcons.imageIcon, size: 16),
              label: const Text('تصدير شهادة PNG'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: onPrintPdf,
              icon: AppIcons.build(AppIcons.print, size: 16, color: t.onAccent),
              label: const Text('طباعة PDF (B&W)'),
            ),
          ],
        ),
      ],
    );
  }
}
