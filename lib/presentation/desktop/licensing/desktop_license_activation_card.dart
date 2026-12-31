import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/queued_dialog_service.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/licensing/desktop_activation_celebration.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Desktop-only compact license activation & subscription summary card.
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
      if (!mounted) return;
      final LicenseState latest = ref.read(licenseProvider);
      ref
          .read(toastProvider.notifier)
          .info(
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

    final (Color badgeColor, Color badgeBg, String badgeLabel) =
        switch (license.status) {
          LicenseStatus.licensedActive => (
              tokens.success,
              tokens.successSoft,
              license.isLinkedSubordinate ? 'مرتبط بنشاط رئيسي' : 'ترخيص مفعّل',
            ),
          LicenseStatus.trialActive => (
              tokens.info,
              tokens.infoSoft,
              'فترة تجريبية (${license.remainingDays} يوم)',
            ),
          LicenseStatus.expired => (
              tokens.warning,
              tokens.warningSoft,
              'منتهي الصلاحية',
            ),
          LicenseStatus.clockTampered => (
              tokens.danger,
              tokens.dangerSoft,
              'تلاعب بالتاريخ',
            ),
          LicenseStatus.invalid => (
              tokens.danger,
              tokens.dangerSoft,
              'غير مفعّل',
            ),
        };

    return Container(
      padding: EdgeInsetsDirectional.all(ds.panelPadding),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(ds.cardRadius),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              AppIcons.build(AppIcons.key, size: 22, color: tokens.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'حالة الترخيص والتفعيل',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Container(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  badgeLabel,
                  style: AppTypography.tabular(
                    Theme.of(context).textTheme.labelSmall ??
                        const TextStyle(fontSize: 11),
                  ).copyWith(color: badgeColor, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 12,
              vertical: 8,
            ),
            decoration: BoxDecoration(
              color: tokens.surfaceElevated,
              borderRadius: BorderRadius.circular(ds.controlRadius),
              border: Border.all(color: tokens.borderSubtle),
            ),
            child: Row(
              children: <Widget>[
                Text(
                  'معرّف الجهاز:',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: SelectableText(
                      license.deviceSerial,
                      style: AppTypography.tabular(
                        Theme.of(context).textTheme.labelLarge ??
                            const TextStyle(fontSize: 13),
                      ).copyWith(color: tokens.accent),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'نسخ معرّف الجهاز',
                  onPressed: license.deviceSerial == '...'
                      ? null
                      : () => _copySerial(license.deviceSerial),
                  icon: AppIcons.build(
                    AppIcons.copy,
                    size: 18,
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (license.expiresDateIso != null) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              'صالح حتى نهاية يوم \u2066${license.expiresDateIso}\u2069 UTC (${license.remainingDays} يوم متبقٍ)',
              style: AppTypography.tabular(
                Theme.of(context).textTheme.bodySmall ??
                    const TextStyle(fontSize: 12),
              ).copyWith(color: tokens.textSecondary),
            ),
          ],
          if (license.message.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              license.message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: license.isAllowed ? tokens.textSecondary : tokens.danger,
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
