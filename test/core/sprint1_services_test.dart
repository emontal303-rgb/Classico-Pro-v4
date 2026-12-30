import 'dart:io';

import 'package:classico_pro/core/diagnostics/rotating_logger.dart';
import 'package:classico_pro/core/icons/brand_assets.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/autocomplete_controller.dart';
import 'package:classico_pro/core/ui_services/queued_dialog_service.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

Color _blendOver(Color foreground, Color background) {
  return Color.alphaBlend(foreground, background);
}

double _contrastRatio(Color a, Color b) {
  final double l1 = a.computeLuminance();
  final double l2 = b.computeLuminance();
  final double lighter = l1 > l2 ? l1 : l2;
  final double darker = l1 > l2 ? l2 : l1;
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('AppTokens full WCAG AA contrast matrix', () {
    test('matches mandated canvas hex values', () {
      expect(AppTokens.dark.canvas, const Color(0xFF0B1120));
      expect(AppTokens.light.canvas, const Color(0xFFF1F5F9));
    });

    test('text, button, badge, and header pairs meet >= 4.5:1', () {
      for (final AppTokens t in const <AppTokens>[
        AppTokens.dark,
        AppTokens.light,
      ]) {
        final ColorScheme cs = t.toColorScheme();
        final String mode = t.isDark ? 'dark' : 'light';
        final Color activeAccent = t.isDark ? t.accent : t.accentStrong;

        void assertAA(String name, Color fg, Color bg) {
          expect(
            _contrastRatio(fg, bg),
            greaterThanOrEqualTo(4.5),
            reason: '$mode: $name failed WCAG AA',
          );
        }

        assertAA('textPrimary/canvas', t.textPrimary, t.canvas);
        assertAA('textPrimary/surface', t.textPrimary, t.surface);
        assertAA('textPrimary/surfaceHeader', t.textPrimary, t.surfaceHeader);
        assertAA('textSecondary/canvas', t.textSecondary, t.canvas);
        assertAA('textSecondary/surface', t.textSecondary, t.surface);
        assertAA(
          'textSecondary/surfaceHeader',
          t.textSecondary,
          t.surfaceHeader,
        );
        assertAA('textMuted/surface', t.textMuted, t.surface);
        assertAA('textMuted/surfaceHeader', t.textMuted, t.surfaceHeader);
        assertAA('onAccent/accent', t.onAccent, t.accent);
        assertAA('onError/danger', cs.onError, t.danger);
        assertAA('onSecondary/purple', cs.onSecondary, t.purple);
        assertAA('onTertiary/success', cs.onTertiary, t.success);
        assertAA(
          'activeAccent/accentSoft@header',
          activeAccent,
          _blendOver(t.accentSoft, t.surfaceHeader),
        );
        assertAA('success/surfaceHeader', t.success, t.surfaceHeader);
        assertAA('warning/surfaceHeader', t.warning, t.surfaceHeader);
        assertAA('danger/surfaceHeader', t.danger, t.surfaceHeader);
        assertAA(
          'success/successSoft',
          t.success,
          _blendOver(t.successSoft, t.surface),
        );
        assertAA(
          'warning/warningSoft',
          t.warning,
          _blendOver(t.warningSoft, t.surface),
        );
        assertAA(
          'danger/dangerSoft',
          t.danger,
          _blendOver(t.dangerSoft, t.surface),
        );
        assertAA(
          'info/infoSoft',
          t.info,
          _blendOver(t.infoSoft, t.surface),
        );
        assertAA(
          'purple/purpleSoft',
          t.purple,
          _blendOver(t.purpleSoft, t.surface),
        );
      }
    });
  });

  group('AppTypography', () {
    test('clamps text scale strictly to 80%-120%', () {
      expect(AppTypography.clampScale(0.40), 0.80);
      expect(AppTypography.clampScale(1.00), 1.00);
      expect(AppTypography.clampScale(1.80), 1.20);
      expect(AppTypography.formatScalePercent(0.80), '80%');
      expect(AppTypography.formatScalePercent(1.20), '120%');
    });
  });

  group('BrandAssets', () {
    test('clamps curated logo indices to 0..63', () {
      expect(BrandAssets.curatedLogoPath(-5), 'assets/logos/logo_0.svg');
      expect(BrandAssets.curatedLogoPath(12), 'assets/logos/logo_12.svg');
      expect(BrandAssets.curatedLogoPath(999), 'assets/logos/logo_63.svg');
    });
  });

  group('RotatingLogger', () {
    test(
      'redacts plain/JSON secrets, JWTs, CP1 keys, emails, and phones while preserving IDs/dates',
      () {
        final String redacted = RotatingLogger.redact(
          'Bearer abc.def jwt=eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.sig123 '
          'key=CP1.eyJhIjoxfQ.sigxyz password=mySecretValue '
          '{"password": "jsonSecretVal", "access_token": "tok_999", '
          '"apikey": "sb_secret_xyz", "pin":"4821"} '
          'email=owner@example.com phone=+20 100 123 4567 local=01012345678 '
          'date=2026-12-27 invoice=2026-000012 '
          'uuid=550e8400-e29b-41d4-a716-446655440000',
        );
        expect(redacted, isNot(contains('abc.def')));
        expect(redacted, isNot(contains('eyJhbGciOiJIUzI1NiJ9')));
        expect(redacted, isNot(contains('CP1.eyJhIjoxfQ')));
        expect(redacted, isNot(contains('mySecretValue')));
        expect(redacted, isNot(contains('jsonSecretVal')));
        expect(redacted, isNot(contains('tok_999')));
        expect(redacted, isNot(contains('sb_secret_xyz')));
        expect(redacted, isNot(contains('4821')));
        expect(redacted, isNot(contains('owner@example.com')));
        expect(redacted, isNot(contains('100 123 4567')));
        expect(redacted, isNot(contains('01012345678')));
        expect(redacted, contains('date=2026-12-27'));
        expect(redacted, contains('invoice=2026-000012'));
        expect(redacted, contains('550e8400-e29b-41d4-a716-446655440000'));
      },
    );

    test('rotates active log file using UTF-8 byte lengths', () async {
      final Directory tempDir = await Directory.systemTemp.createTemp(
        'classico_logger_test_',
      );
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });

      final RotatingLogger logger = RotatingLogger(
        logDirectory: tempDir,
        maxFileBytes: 180,
        maxRotatedFiles: 2,
      );

      for (var i = 0; i < 6; i++) {
        await logger.info('Test', 'سجل عربي تجريبي رقم $i للاختبار');
      }
      await logger.flush();

      final File current = File(
        p.join(tempDir.path, 'logs', 'classico_pro_current.log'),
      );
      final File rotated = File(
        p.join(tempDir.path, 'logs', 'classico_pro_1.log'),
      );
      expect(current.existsSync(), isTrue);
      expect(rotated.existsSync(), isTrue);
      expect(logger.droppedWriteCount, 0);
    });
  });

  group('ToastController', () {
    test('creates unique UUID IDs and caps visible stack', () {
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);

      final ToastController notifier = container.read(toastProvider.notifier);
      final Set<String> ids = <String>{};
      for (var i = 0; i < 6; i++) {
        ids.add(notifier.info('رسالة رقم $i'));
      }

      expect(ids.length, 6);
      final List<AppToast> visible = container.read(toastProvider);
      expect(visible.length, ToastController.maxVisibleToasts);
      expect(visible.first.message, 'رسالة رقم 2');

      notifier.dismiss(visible.first.id);
      expect(container.read(toastProvider).length, 3);
      notifier.clearAll();
      expect(container.read(toastProvider), isEmpty);
    });
  });

  group('QueuedDialogController', () {
    test('serializes concurrent dialogs in strict FIFO order', () async {
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);

      final QueuedDialogController notifier = container.read(
        queuedDialogProvider.notifier,
      );

      final Future<bool> first = notifier.showConfirm(
        title: 'الأول',
        message: 'تأكيد أول',
      );
      final Future<String?> second = notifier.showPrompt(
        title: 'الثاني',
        message: 'أدخل اسماً',
      );

      expect(container.read(queuedDialogProvider)?.title, 'الأول');
      expect(notifier.pendingCount, 1);

      notifier.resolveActive(true);
      expect(await first, isTrue);
      expect(container.read(queuedDialogProvider)?.title, 'الثاني');

      notifier.resolveActive('طاولة 5');
      expect(await second, 'طاولة 5');
      expect(container.read(queuedDialogProvider), isNull);
    });
  });

  group('AutocompleteSuggestionController', () {
    test('normalizes Arabic, ranks prefix first, and emits typed ignore events', () {
      final List<(String, bool)> events = <(String, bool)>[];
      final AutocompleteSuggestionController controller =
          AutocompleteSuggestionController(
            initialItems: <String>[
              'قهوة تركي',
              'أحمد علي',
              'شاي بالنعناع',
              'إسبرسو دبل',
              'كابتشينو قهوة',
            ],
            onIgnoredChanged: (String key, bool ignored) =>
                events.add((key, ignored)),
          );

      final List<String> coffee = controller.filter('قهوه');
      expect(coffee.first, 'قهوة تركي');
      expect(coffee, contains('كابتشينو قهوة'));
      expect(controller.filter('احمد'), <String>['أحمد علي']);

      controller.ignoreSuggestion('قهوة تركي');
      controller.ignoreSuggestion('قهوه تركي'); // duplicate must not double-emit
      expect(events.length, 1);
      expect(events.first.$2, isTrue);
      expect(controller.filter('قهوه'), <String>['كابتشينو قهوة']);

      controller.restoreSuggestion('قهوة تركي');
      expect(events.last.$2, isFalse);
      expect(controller.filter('قهوه').first, 'قهوة تركي');

      controller.ignoreSuggestion('شاي بالنعناع');
      controller.clearIgnored();
      expect(events.last.$2, isFalse);
    });
  });
}
