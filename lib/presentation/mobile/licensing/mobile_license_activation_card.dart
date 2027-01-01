import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/incoming_link_watcher.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/queued_dialog_service.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/mobile/licensing/mobile_activation_celebration.dart';
import 'package:classico_pro/presentation/mobile/licensing/mobile_license_status_banner.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Mobile-only touch-first license activation card (`>= 48dp` actions)
/// inspired by Count Marble's desktop licensing hub.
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
      await ref
          .read(incomingLinkWatcherProvider.notifier)
          .refreshNow(clearDismissed: true);
      if (!mounted) return;
      final LicenseState latest = ref.read(licenseProvider);
      ref.read(toastProvider.notifier).info(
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
    final MobileLicenseVisuals visuals =
        resolveMobileLicenseVisuals(context, license);

    return Container(
      padding: EdgeInsetsDirectional.all(ms.cardPadding),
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
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 42,
                height: 42,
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
                  size: 21,
                  color: visuals.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'الترخيص والاشتراك',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      visuals.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: visuals.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: ms.minTouchTarget,
                height: ms.minTouchTarget,
                child: IconButton(
                  tooltip: 'تحديث حالة الاشتراك',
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
                          size: 20,
                          color: tokens.textSecondary,
                        ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Hero Remaining Days Avatar + Highlighted Expiry Date Banner
          MobileLicenseStatusBanner(license: license, visuals: visuals),
          const SizedBox(height: 10),
          // Compact Hardware ID Row (`>= 48dp` copy button)
          Container(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 4, 8),
            decoration: BoxDecoration(
              color: tokens.surfaceElevated,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: tokens.borderSubtle),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    AppIcons.build(
                      AppIcons.mobile,
                      size: 14,
                      color: tokens.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'معرّف هذا الهاتف',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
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
                              letterSpacing: 0.3,
                            ),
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
