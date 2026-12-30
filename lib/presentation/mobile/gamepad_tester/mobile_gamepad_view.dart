import 'package:classico_pro/core/gamepad/gamepad_controller.dart';
import 'package:classico_pro/core/gamepad/gamepad_models.dart';
import 'package:classico_pro/core/gamepad/gamepad_pdf_builder.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Touch-first Android Gamepad Tester view (`0%` desktop imports, LTR visualizer).
class MobileGamepadView extends ConsumerWidget {
  const MobileGamepadView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens t = AppTokens.of(context);
    final GamepadLiveState g = ref.watch(gamepadProvider);
    final GamepadControllerNotifier ctrl = ref.read(gamepadProvider.notifier);
    final String businessName =
        ref.watch(activeStaffSessionProvider)?.businessName ?? 'Classico Pro';

    return ListView(
      padding: const EdgeInsetsDirectional.all(14),
      children: <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsetsDirectional.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    AppIcons.build(
                      g.connected ? AppIcons.gamepadActive : AppIcons.gamepadRegular,
                      size: 26,
                      color: g.connected ? t.success : t.textMuted,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(g.controllerName, style: Theme.of(context).textTheme.titleMedium),
                          Text(
                            'الاستجابة: ${g.pollingHz} Hz · البطارية: ${g.battery.levelLabel}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: FilledButton.icon(
                    onPressed: g.wizardActive ? ctrl.cancelWizard : ctrl.startWizard,
                    icon: AppIcons.build(g.wizardActive ? AppIcons.close : AppIcons.listChecks, size: 18, color: t.onAccent),
                    label: Text(g.wizardActive ? 'إلغاء المعالج' : 'بدء الفحص الإرشادي'),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (g.wizardActive && g.currentWizardStep != null)
          Semantics(
            liveRegion: true,
            child: Card(
              color: t.surface,
              child: Container(
                decoration: BoxDecoration(
                  color: t.accentSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ListTile(
                  title: Text('خطوة ${g.wizardStepIndex + 1}/${kGamepadWizardSteps.length}'),
                  subtitle: Text(g.currentWizardStep!.instructionAr),
                  trailing: TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: t.isDark ? t.accent : t.accentStrong,
                    ),
                    onPressed: ctrl.skipWizardStep,
                    child: const Text('تخطي'),
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsetsDirectional.all(12),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('Buttons', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: PadButtonId.values
                        .map((PadButtonId b) {
                          final bool active = g.pressedButtons.contains(b);
                          return Chip(
                            backgroundColor: active ? t.accent : t.surfaceElevated,
                            label: Text(
                              b.label,
                              style: TextStyle(
                                fontSize: 11,
                                color: active ? t.onAccent : t.textSecondary,
                              ),
                            ),
                          );
                        })
                        .toList(growable: false),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    children: <Widget>[
                      Text(
                        'L3: ${(g.maxLeftDrift * 100).toStringAsFixed(1)}% (${g.leftHealth.labelAr})',
                        style: AppTypography.tabular(const TextStyle(fontSize: 12)),
                      ),
                      Text(
                        'R3: ${(g.maxRightDrift * 100).toStringAsFixed(1)}% (${g.rightHealth.labelAr})',
                        style: AppTypography.tabular(const TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        if (g.lastScorecard != null) ...<Widget>[
          const SizedBox(height: 10),
          Card(
            child: ListTile(
              title: Text('التقييم: ${g.lastScorecard!.overallScore}% (${g.lastScorecard!.ratingLabelAr})'),
              subtitle: Text('خطوات مجتازة: ${g.lastScorecard!.passedButtons}/${g.lastScorecard!.totalButtons}'),
              trailing: FilledButton.icon(
                onPressed: () => GamepadPdfBuilder.printCertificate(
                  businessName: businessName,
                  card: g.lastScorecard!,
                ),
                icon: AppIcons.build(AppIcons.print, size: 16, color: t.onAccent),
                label: const Text('PDF'),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
