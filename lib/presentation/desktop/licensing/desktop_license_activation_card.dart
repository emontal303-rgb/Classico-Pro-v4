import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/incoming_link_watcher.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/queued_dialog_service.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/licensing/desktop_activation_celebration.dart';
import 'package:classico_pro/presentation/desktop/licensing/desktop_license_status_banner.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Desktop-only license activation & subscription summary card inspired by
/// Count Marble's desktop licensing hub.
class DesktopLicenseActivationCard extends ConsumerStatefulWidget {
  const DesktopLicenseActivationCard({super.key});

  @override
  ConsumerState<DesktopLicenseActivationCard> createState() =>
      _DesktopLicenseActivationCardState();
}

class _DesktopLicenseActivationCardState
    extends ConsumerState<DesktopLicenseActivationCard> {
  final TextEditingController _keyController = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _copySerial(String serial) async {
    await Clipboard.setData(ClipboardData(text: serial));
    if (!mounted) return;
    ref.read(toastProvider.notifier).success('تم نسخ معرّف الجهاز.');
  }

  Future<void> _pasteAndActivate() async {
    String raw = _keyController.text.trim();
    if (raw.isEmpty) {
      final ClipboardData? clip = await Clipboard.getData(Clipboard.kTextPlain);
      raw = clip?.text?.trim() ?? '';
      if (!mounted) return;
      if (raw.isNotEmpty) {
        _keyController.text = raw;
      }
    }
    if (raw.isEmpty) {
      if (!mounted) return;
      ref.read(toastProvider.notifier).warning('الصق مفتاح التفعيل أولاً.');
      return;
    }

    setState(() => _submitting = true);
    try {
      final LicenseState result =
          await ref.read(licenseProvider.notifier).activateWithKey(raw);
      if (!mounted) return;
      if (result.isAllowed) {
        _keyController.clear();
        ref.read(toastProvider.notifier).success(
          'تم تفعيل الترخيص بنجاح — مرحباً بك في Classico Pro!',
          title: 'تفعيل الاشتراك',
        );
        final String? exp = result.expiresAtUtc?.toIso8601String().split('T').first;
        await DesktopActivationCelebration.show(
          context,
          planLabel: result.plan,
          businessName: result.businessName,
          expiresLabel: exp,
          maxDevices: result.maxDevices,
        );
      } else {
        ref.read(toastProvider.notifier).error(result.message);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _confirmUnlink() async {
    final bool ok = await ref.read(queuedDialogProvider.notifier).showConfirm(
      title: 'فض الارتباط بالجهاز الرئيسي',
      message:
          'سيتم مسح البيانات المحلية المرتبطة بالنشاط السابق لحماية الخصوصية. هل تريد المتابعة؟',
      tone: DialogTone.danger,
      confirmLabel: 'فض الارتباط',
      cancelLabel: 'إلغاء',
    );
    if (!ok || !mounted) return;
    await ref.read(licenseProvider.notifier).unlinkAndWipe();
  }

  Future<void> _syncStatus() async {
    setState(() => _submitting = true);
    try {
      await ref.read(licenseProvider.notifier).initialize();
      await ref
          .read(incomingLinkWatcherProvider.notifier)
          .refreshNow(clearDismissed: true);
      if (!mounted) return;
      final LicenseState latest = ref.read(licenseProvider);
      ref.read(toastProvider.notifier).info(
        latest.isAllowed
            ? 'الحالة محدّثة — متبقٍ ${latest.remainingDays} يوم.'
            : latest.message,
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);
    final LicenseState license = ref.watch(licenseProvider);
    final DesktopLicenseVisuals visuals =
        resolveDesktopLicenseVisuals(context, license);

    return Container(
      padding: EdgeInsetsDirectional.all(ds.panelPadding + 2),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: visuals.accent.withValues(alpha: tokens.isDark ? 0.55 : 0.60),
          width: 1.4,
        ),
        boxShadow: tokens.isDark
            ? null
            : <BoxShadow>[
                BoxShadow(
                  color: visuals.accent.withValues(alpha: 0.08),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // Header: status icon badge + title/subtitle + sync button
          Row(
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: visuals.accentSoft,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: visuals.accent.withValues(alpha: 0.25),
                  ),
                ),
                alignment: Alignment.center,
                child: AppIcons.build(
                  visuals.icon,
                  size: 22,
                  color: visuals.accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'حالة الترخيص والتفعيل',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      visuals.subtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: visuals.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'مزامنة حالة الترخيص',
                onPressed: _submitting ? null : _syncStatus,
                icon: _submitting
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: visuals.accent,
                        ),
                      )
                    : AppIcons.build(
                        AppIcons.refresh,
                        size: 19,
                        color: tokens.textSecondary,
                      ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Hero Remaining Days Avatar + Highlighted Expiry Date Banner
          DesktopLicenseStatusBanner(license: license, visuals: visuals),
          const SizedBox(height: 10),
          // Compact Single-Line Hardware ID Row
          Container(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 12,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: tokens.surfaceElevated,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: tokens.borderSubtle),
            ),
            child: Row(
              children: <Widget>[
                AppIcons.build(
                  AppIcons.desktop,
                  size: 17,
                  color: tokens.textSecondary,
                ),
                const SizedBox(width: 8),
                Text(
                  'معرّف الجهاز:',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: tokens.textSecondary,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerEnd,
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: SelectableText(
                          license.deviceSerial,
                          maxLines: 1,
                          style: AppTypography.tabular(
                            Theme.of(context).textTheme.labelLarge ??
                                const TextStyle(fontSize: 13),
                          ).copyWith(
                            color: tokens.isDark
                                ? tokens.accent
                                : tokens.accentStrong,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'نسخ معرّف الجهاز',
                  visualDensity: VisualDensity.compact,
                  onPressed: license.deviceSerial == '...'
                      ? null
                      : () => _copySerial(license.deviceSerial),
                  icon: AppIcons.build(
                    AppIcons.copy,
                    size: 17,
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (!license.isAllowed && license.message.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: 12,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                color: tokens.dangerSoft,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: tokens.danger.withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                license.message,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: tokens.danger,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _keyController,
            textDirection: TextDirection.ltr,
            maxLines: 2,
            minLines: 1,
            decoration: const InputDecoration(
              labelText: 'مفتاح التفعيل (CP1.payload.signature)',
              hintText: 'CP1....',
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              FilledButton.icon(
                onPressed: _submitting ? null : _pasteAndActivate,
                icon: AppIcons.build(
                  AppIcons.shield,
                  size: 16,
                  color: tokens.onAccent,
                ),
                label: Text(_submitting ? 'جارٍ التحقق...' : 'لصق وتفعيل'),
              ),
              OutlinedButton.icon(
                onPressed: _submitting ? null : _syncStatus,
                icon: AppIcons.build(
                  AppIcons.refresh,
                  size: 16,
                  color: tokens.textPrimary,
                ),
                label: const Text('مزامنة الحالة'),
              ),
              if (license.isLinkedSubordinate)
                OutlinedButton.icon(
                  onPressed: _confirmUnlink,
                  icon: AppIcons.build(
                    AppIcons.unlink,
                    size: 16,
                    color: tokens.danger,
                  ),
                  label: Text(
                    'فض الارتباط',
                    style: TextStyle(color: tokens.danger),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
