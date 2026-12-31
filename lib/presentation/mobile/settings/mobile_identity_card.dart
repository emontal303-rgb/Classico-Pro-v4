import 'dart:io';

import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/icons/brand_assets.dart';
import 'package:classico_pro/core/security/biometric_auth_service.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/settings/identity_pricing_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Business Identity card merged cleanly into Android `النظام` tab.
class MobileIdentityCard extends ConsumerStatefulWidget {
  const MobileIdentityCard({super.key, required this.canEdit});
  final bool canEdit;

  @override
  ConsumerState<MobileIdentityCard> createState() => _MobileIdentityCardState();
}

class _MobileIdentityCardState extends ConsumerState<MobileIdentityCard> {
  final TextEditingController _nameCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() async {
      await ref.read(identityPricingProvider.notifier).refresh();
      await ref.read(biometricAuthProvider.notifier).hydrate();
      if (mounted) {
        _nameCtrl.text = ref.read(identityPricingProvider).businessName;
      }
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final Color accentFg = tokens.isDark ? tokens.accent : tokens.accentStrong;
    final IdentityPricingState identity = ref.watch(identityPricingProvider);
    final File? logoFile =
        identity.logoPath != null && File(identity.logoPath!).existsSync()
            ? File(identity.logoPath!)
            : null;
    return Container(
      margin: const EdgeInsetsDirectional.only(bottom: 12),
      padding: const EdgeInsetsDirectional.all(14),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              AppIcons.build(AppIcons.palette, size: 19, color: accentFg),
              const SizedBox(width: 8),
              const Text(
                'هوية النشاط التجاري والشعار',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: tokens.surfaceElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: tokens.borderSubtle),
                ),
                clipBehavior: Clip.antiAlias,
                child: logoFile != null
                    ? Image.file(logoFile, fit: BoxFit.cover)
                    : Image.asset(BrandAssets.appIconPath, fit: BoxFit.cover),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    SizedBox(
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed: widget.canEdit
                            ? () async {
                                final String? err = await ref
                                    .read(identityPricingProvider.notifier)
                                    .pickAndImportLogo();
                                if (!mounted) return;
                                if (err != null) {
                                  ref.read(toastProvider.notifier).error(err);
                                } else if (ref.read(identityPricingProvider).logoPath != null) {
                                  ref.read(toastProvider.notifier).success(
                                    'تم تطبيق الشعار الجديد على البرنامج والفواتير.',
                                  );
                                }
                              }
                            : null,
                        icon: AppIcons.build(AppIcons.upload, size: 16),
                        label: const Text('اختيار شعار'),
                      ),
                    ),
                    if (logoFile != null)
                      SizedBox(
                        height: 48,
                        child: TextButton.icon(
                          onPressed: widget.canEdit
                              ? () async {
                                  final String? err = await ref
                                      .read(identityPricingProvider.notifier)
                                      .resetLogoToDefault();
                                  if (!mounted) return;
                                  if (err != null) {
                                    ref.read(toastProvider.notifier).error(err);
                                  } else {
                                    ref.read(toastProvider.notifier).success(
                                      'تمت العودة إلى الشعار الافتراضي.',
                                    );
                                  }
                                }
                              : null,
                          icon: AppIcons.build(AppIcons.refresh, size: 16),
                          label: const Text('الافتراضي'),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _nameCtrl,
            enabled: widget.canEdit,
            decoration: const InputDecoration(labelText: 'اسم النشاط التجاري'),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 48,
            child: FilledButton(
              onPressed: widget.canEdit
                  ? () async {
                      final String? err = await ref
                          .read(identityPricingProvider.notifier)
                          .updateBusinessName(_nameCtrl.text);
                      if (!mounted) return;
                      if (err != null) {
                        ref.read(toastProvider.notifier).error(err);
                      } else {
                        ref.read(toastProvider.notifier).success('تم حفظ اسم النشاط بنجاح.');
                      }
                    }
                  : null,
              child: const Text('حفظ الاسم'),
            ),
          ),
          if (ref.watch(biometricAuthProvider).isSupported) ...<Widget>[
            const SizedBox(height: 12),
            Divider(color: tokens.borderSubtle),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: Icon(Icons.fingerprint_rounded, color: accentFg, size: 26),
              title: const Text('الدخول بالبصمة', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                ref.watch(biometricAuthProvider).isEnabled
                    ? 'مفعّل لحساب ${ref.watch(biometricAuthProvider).savedUserName ?? ''}'
                    : 'تسجيل دخول سريع وآمن ببصمة الهاتف',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              value: ref.watch(biometricAuthProvider).isEnabled,
              onChanged: (bool enable) async {
                final StaffSession? session = ref.read(activeStaffSessionProvider);
                if (session == null) return;
                final String? err = await ref
                    .read(biometricAuthProvider.notifier)
                    .setEnabled(
                      enable: enable,
                      userId: session.userId,
                      userName: session.effectiveName,
                    );
                if (!mounted) return;
                if (err != null) {
                  ref.read(toastProvider.notifier).error(err);
                } else {
                  ref.read(toastProvider.notifier).success(
                    enable ? 'تم تفعيل الدخول بالبصمة بنجاح!' : 'تم إيقاف الدخول بالبصمة.',
                    title: 'البصمة',
                  );
                }
              },
            ),
          ],
        ],
      ),
    );
  }
}
