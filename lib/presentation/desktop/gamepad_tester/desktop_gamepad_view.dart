import 'dart:ui' as ui;

import 'package:classico_pro/core/gamepad/gamepad_controller.dart';
import 'package:classico_pro/core/gamepad/gamepad_models.dart';
import 'package:classico_pro/core/gamepad/gamepad_pdf_builder.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/gamepad_tester/desktop_dualsense_visualizer.dart';
import 'package:classico_pro/presentation/desktop/gamepad_tester/desktop_gamepad_scorecard.dart';
import 'package:classico_pro/presentation/desktop/gamepad_tester/desktop_stick_radar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

/// Windows Desktop Gamepad Tester Command Center (`0%` mobile imports,
/// **LTR** DualSense button visualizer, real XInput battery & rumble,
/// real Polling Hz, exact `8%`/`18%` drift rings, 14-step Wizard & Scorecard).
class DesktopGamepadView extends ConsumerStatefulWidget {
  const DesktopGamepadView({super.key});

  @override
  ConsumerState<DesktopGamepadView> createState() => _DesktopGamepadViewState();
}

class _DesktopGamepadViewState extends ConsumerState<DesktopGamepadView> {
  final GlobalKey _certKey = GlobalKey();

  Future<void> _exportPngCard(GamepadScorecard card) async {
    try {
      final RenderRepaintBoundary? boundary =
          _certKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final ui.Image img = await boundary.toImage(pixelRatio: 2.5);
      final ByteData? bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return;
      await Printing.sharePdf(
        bytes: bytes.buffer.asUint8List(),
        filename: 'gamepad_certificate.png',
      );
    } on Exception catch (e) {
      if (mounted) ref.read(toastProvider.notifier).error('$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    final GamepadLiveState g = ref.watch(gamepadProvider);
    final GamepadControllerNotifier ctrl = ref.read(gamepadProvider.notifier);
    final String businessName =
        ref.watch(activeStaffSessionProvider)?.businessName ?? 'Classico Pro';

    return SingleChildScrollView(
      padding: const EdgeInsetsDirectional.fromSTEB(10, 8, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            padding: const EdgeInsetsDirectional.all(12),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: t.borderSubtle),
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    AppIcons.build(
                      g.connected ? AppIcons.gamepadActive : AppIcons.gamepadRegular,
                      size: 22,
                      color: g.connected ? t.success : t.textMuted,
                    ),
                    const SizedBox(width: 8),
                    Text(g.controllerName, style: Theme.of(context).textTheme.titleSmall),
                  ],
                ),
                Chip(
                  label: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      '${g.pollingHz} Hz',
                      style: AppTypography.tabular(const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
                Chip(
                  avatar: AppIcons.build(
                    AppIcons.lightning,
                    size: 15,
                    color: g.battery.isAvailable ? t.success : t.textMuted,
                  ),
                  label: Text(
                    g.battery.isAvailable
                        ? 'البطارية: ${g.battery.levelLabel} (${g.battery.typeLabel})'
                        : 'البطارية: ${g.battery.levelLabel}',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: ctrl.refreshControllers,
                  icon: AppIcons.build(AppIcons.refresh, size: 16),
                  label: const Text('تحديث'),
                ),
                FilledButton.icon(
                  onPressed: g.wizardActive ? ctrl.cancelWizard : ctrl.startWizard,
                  icon: AppIcons.build(
                    g.wizardActive ? AppIcons.close : AppIcons.listChecks,
                    size: 16,
                    color: t.onAccent,
                  ),
                  label: Text(
                    g.wizardActive ? 'إلغاء المعالج' : 'بدء الفحص الإرشادي (14 خطوة)',
                  ),
                ),
              ],
            ),
          ),
          if (g.statusMessage != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(g.statusMessage!, style: TextStyle(color: t.warning, fontSize: 12)),
          ],
          const SizedBox(height: 14),
          if (g.wizardActive && g.currentWizardStep != null) ...<Widget>[
            Semantics(
              liveRegion: true,
              child: Container(
                padding: const EdgeInsetsDirectional.all(14),
                decoration: BoxDecoration(
                  color: t.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: t.accent),
                ),
                child: Container(
                  padding: const EdgeInsetsDirectional.all(10),
                  decoration: BoxDecoration(
                    color: t.accentSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'خطوة ${g.wizardStepIndex + 1} من ${kGamepadWizardSteps.length}',
                              style: TextStyle(
                                color: t.isDark ? t.accent : t.accentStrong,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              g.currentWizardStep!.instructionAr,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ],
                        ),
                      ),
                      OutlinedButton(
                        onPressed: ctrl.skipWizardStep,
                        child: const Text('تخطي هذا الزر'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                flex: 3,
                child: Container(
                  padding: const EdgeInsetsDirectional.all(12),
                  decoration: BoxDecoration(
                    color: t.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: t.borderSubtle),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('المعاينة الحية لذراع التحكم (DualSense)', style: Theme.of(context).textTheme.titleSmall),
                      const SizedBox(height: 8),
                      DesktopDualSenseVisualizer(state: g),
                      const SizedBox(height: 10),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Row(
                          children: <Widget>[
                            Expanded(child: _TriggerBar(label: 'L2 / LT', value: g.l2Value)),
                            const SizedBox(width: 12),
                            Expanded(child: _TriggerBar(label: 'R2 / RT', value: g.r2Value)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text('فحص الاهتزاز (Rumble — XInput)', style: Theme.of(context).textTheme.titleSmall),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Slider(
                              value: g.rumbleIntensity,
                              divisions: 10,
                              label: '${(g.rumbleIntensity * 100).round()}%',
                              semanticFormatterCallback: (double v) =>
                                  'قوة الاهتزاز ${(v * 100).round()} بالمئة',
                              onChanged: ctrl.setRumbleIntensity,
                            ),
                          ),
                          Text('${(g.rumbleIntensity * 100).round()}%'),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: <Widget>[
                          OutlinedButton(
                            onPressed: () => ctrl.triggerRumble(durationMs: 300),
                            child: const Text('نبضة 300ms'),
                          ),
                          FilledButton(
                            onPressed: () => ctrl.triggerRumble(durationMs: 1500),
                            child: const Text('مستمر 1.5s'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                flex: 2,
                child: Container(
                  padding: const EdgeInsetsDirectional.all(14),
                  decoration: BoxDecoration(
                    color: t.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: t.borderSubtle),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: <Widget>[
                          Text('رادار الأنالوج (8% / 18%)', style: Theme.of(context).textTheme.titleSmall),
                          TextButton(
                            onPressed: ctrl.resetDriftMeasurements,
                            child: const Text('تصفير الذروة'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        alignment: WrapAlignment.spaceEvenly,
                        spacing: 12,
                        runSpacing: 12,
                        children: <Widget>[
                          DesktopStickRadar(
                            label: 'L3 Left',
                            x: g.leftX,
                            y: g.leftY,
                            maxDrift: g.maxLeftDrift,
                            health: g.leftHealth,
                          ),
                          DesktopStickRadar(
                            label: 'R3 Right',
                            x: g.rightX,
                            y: g.rightY,
                            maxDrift: g.maxRightDrift,
                            health: g.rightHealth,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Divider(color: t.borderSubtle, height: 1),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          AppIcons.build(
                            AppIcons.lightning,
                            size: 16,
                            color: g.battery.isAvailable ? t.success : t.textMuted,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'حالة البطارية الحقيقية (XInput): ${g.battery.levelLabel}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: g.battery.isAvailable ? t.textPrimary : t.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'لا يدعم Windows/XInput قراءة الجهد أو صحة الخلايا أو تصفير شريحة البطارية؛ '
                        'يتم عرض مستوى الشحن الحقيقي فقط دون أرقام محاكاة.',
                        style: TextStyle(fontSize: 11.5, color: t.textMuted),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'شهادة الفحص (PNG / PDF): تظهر تلقائياً بعد إتمام الفحص الإرشادي (14 خطوة).',
                        style: TextStyle(fontSize: 11.5, color: t.textSecondary),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (g.lastScorecard != null) ...<Widget>[
            const SizedBox(height: 16),
            DesktopGamepadScorecard(
              certKey: _certKey,
              businessName: businessName,
              card: g.lastScorecard!,
              onExportPng: () => _exportPngCard(g.lastScorecard!),
              onPrintPdf: () => GamepadPdfBuilder.printCertificate(
                businessName: businessName,
                card: g.lastScorecard!,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TriggerBar extends StatelessWidget {
  const _TriggerBar({required this.label, required this.value});
  final String label;
  final double value;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('$label (${(value * 100).round()}%)', style: TextStyle(fontSize: 12, color: t.textSecondary)),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: value.clamp(0.0, 1.0),
            minHeight: 10,
            backgroundColor: t.surfaceElevated,
            valueColor: AlwaysStoppedAnimation<Color>(t.accent),
            semanticsLabel: 'قوة الضغط على $label',
            semanticsValue: '${(value * 100).round()}%',
          ),
        ),
      ],
    );
  }
}
