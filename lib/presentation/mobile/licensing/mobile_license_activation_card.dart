import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/queued_dialog_service.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/mobile/licensing/mobile_activation_celebration.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Mobile-only touch-first license activation card (`>= 48dp` actions).
class MobileLicenseActivationCard extends ConsumerStatefulWidget {
  const MobileLicenseActivationCard({super.key});

  @override
  ConsumerState<MobileLicenseActivationCard> createState() =>
      _MobileLicenseActivationCardState();
}

class _MobileLicenseActivationCardState
    extends ConsumerState<MobileLicenseActivationCard> {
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
          'تم تفعيل الترخيص بنجاح!',
          title: 'تفعيل الاشتراك',
        );
        final String? exp = result.expiresAtUtc?.toIso8601String().split('T').first;
        await MobileActivationCelebration.show(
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
      title: 'فض الارتباط',
      message: 'سيتم مسح البيانات المحلية للنشاط السابق لحماية الخصوصية. متابعة؟',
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
                ? 'تم التحديث — متبقٍ ${latest.remainingDays} يوم.'
                : latest.message,
          );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final MobileDesignSystem ms = MobileDesignSystem.of(context);
    final LicenseState license = ref.watch(licenseProvider);

    final (Color badgeColor, Color badgeBg, String badgeLabel) =
        switch (license.status) {
          LicenseStatus.licensedActive => (
              tokens.success,
              tokens.successSoft,
              license.isLinkedSubordinate ? 'مرتبط برئيسي' : 'مفعّل',
            ),
          LicenseStatus.trialActive => (
              tokens.info,
              tokens.infoSoft,
              'تجريبي ${license.remainingDays}ي',
            ),
          LicenseStatus.expired => (
              tokens.warning,
              tokens.warningSoft,
              'منتهي',
            ),
          LicenseStatus.clockTampered => (
              tokens.danger,
              tokens.dangerSoft,
              'خطأ تاريخ',
            ),
          LicenseStatus.invalid => (
              tokens.danger,
              tokens.dangerSoft,
              'غير مفعّل',
            ),
        };

    return Container(
      padding: EdgeInsetsDirectional.all(ms.cardPadding),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(ms.cardRadius),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              AppIcons.build(AppIcons.key, size: 22, color: tokens.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'الترخيص والاشتراك',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Container(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  badgeLabel,
                  style: AppTypography.tabular(
                    Theme.of(context).textTheme.labelSmall ??
                        const TextStyle(fontSize: 12),
                  ).copyWith(color: badgeColor, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
            decoration: BoxDecoration(
              color: tokens.surfaceElevated,
              borderRadius: BorderRadius.circular(ms.controlRadius),
              border: Border.all(color: tokens.borderSubtle),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'معرّف هذا الهاتف',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 4),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: SelectableText(
                          license.deviceSerial,
                          style: AppTypography.tabular(
                            Theme.of(context).textTheme.labelLarge ??
                                const TextStyle(fontSize: 13),
                          ).copyWith(
                            color: tokens.isDark
                                ? tokens.accent
                                : tokens.accentStrong,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: ms.minTouchTarget,
                      height: ms.minTouchTarget,
                      child: IconButton(
                        tooltip: 'نسخ',
                        onPressed: license.deviceSerial == '...'
                            ? null
                            : () => _copySerial(license.deviceSerial),
                        icon: AppIcons.build(
                          AppIcons.copy,
                          size: 20,
                          color: tokens.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (license.expiresDateIso != null) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              'صالح حتى \u2066${license.expiresDateIso}\u2069 UTC (${license.remainingDays} يوم)',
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
            maxLines: 3,
            minLines: 1,
            decoration: const InputDecoration(
              labelText: 'مفتاح CP1',
              hintText: 'CP1.payload.signature',
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: ms.primaryActionHeight,
            child: FilledButton.icon(
              onPressed: _submitting ? null : _pasteAndActivate,
              icon: AppIcons.build(
                AppIcons.shield,
                size: 18,
                color: tokens.onAccent,
              ),
              label: Text(_submitting ? 'جارٍ التحقق...' : 'لصق وتفعيل المفتاح'),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: ms.minTouchTarget,
            child: OutlinedButton.icon(
              onPressed: _submitting ? null : _syncStatus,
              icon: AppIcons.build(
                AppIcons.refresh,
                size: 18,
                color: tokens.textPrimary,
              ),
              label: const Text('مزامنة حالة الاشتراك'),
            ),
          ),
          if (license.isLinkedSubordinate) ...<Widget>[
            const SizedBox(height: 8),
            SizedBox(
              height: ms.minTouchTarget,
              child: OutlinedButton.icon(
                onPressed: _confirmUnlink,
                icon: AppIcons.build(
                  AppIcons.unlink,
                  size: 18,
                  color: tokens.danger,
                ),
                label: Text(
                  'فض الارتباط',
                  style: TextStyle(color: tokens.danger),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
