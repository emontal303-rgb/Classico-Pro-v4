import 'dart:io';

import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/icons/brand_assets.dart';
import 'package:classico_pro/core/settings/identity_pricing_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Business Identity card (name + logo outside DB) merged cleanly into
/// Desktop `النظام` tab.
class DesktopIdentityCard extends ConsumerStatefulWidget {
  const DesktopIdentityCard({super.key, required this.canWrite});
  final bool canWrite;

  @override
  ConsumerState<DesktopIdentityCard> createState() =>
      _DesktopIdentityCardState();
}

class _DesktopIdentityCardState extends ConsumerState<DesktopIdentityCard> {
  final TextEditingController _nameCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() async {
      await ref.read(identityPricingProvider.notifier).refresh();
      if (!mounted) return;
      _nameCtrl.text = ref.read(identityPricingProvider).businessName;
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
    final IdentityPricingState state = ref.watch(identityPricingProvider);
    final File? logoFile =
        state.logoPath != null && File(state.logoPath!).existsSync()
            ? File(state.logoPath!)
            : null;
    final Color accentFg = tokens.isDark ? tokens.accent : tokens.accentStrong;

    return Container(
      padding: const EdgeInsetsDirectional.all(16),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              AppIcons.build(AppIcons.palette, size: 19, color: accentFg),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'هوية النشاط التجاري والشعار',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: tokens.surfaceElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: tokens.borderSubtle),
                ),
                clipBehavior: Clip.antiAlias,
                child: logoFile != null
                    ? Image.file(
                        logoFile,
                        fit: BoxFit.cover,
                        semanticLabel: 'شعار النشاط التجاري المخصص',
                      )
                    : Image.asset(
                        BrandAssets.appIconPath,
                        fit: BoxFit.cover,
                        semanticLabel: 'الشعار الافتراضي للبرنامج',
                        errorBuilder: (BuildContext _, Object _, StackTrace? _) =>
                            Center(
                              child: AppIcons.build(
                                AppIcons.imageIcon,
                                size: 28,
                                color: tokens.textMuted,
                              ),
                            ),
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    SizedBox(
                      width: 240,
                      child: TextField(
                        controller: _nameCtrl,
                        enabled: widget.canWrite,
                        decoration: const InputDecoration(
                          labelText: 'اسم البرنامج / النشاط التجاري',
                        ),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: widget.canWrite
                          ? () async {
                              final String? err = await ref
                                  .read(identityPricingProvider.notifier)
                                  .updateBusinessName(_nameCtrl.text);
                              if (!mounted) return;
                              if (err != null) {
                                ref.read(toastProvider.notifier).error(err);
                              } else {
                                ref.read(toastProvider.notifier).success(
                                  'تم حفظ اسم النشاط وتحديث الهيدر والمزامنة.',
                                );
                              }
                            }
                          : null,
                      icon: AppIcons.build(AppIcons.check, size: 16, color: tokens.onAccent),
                      label: const Text('حفظ الاسم'),
                    ),
                    OutlinedButton.icon(
                      onPressed: widget.canWrite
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
                    if (logoFile != null)
                      TextButton.icon(
                        onPressed: widget.canWrite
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
                        label: const Text('العودة للافتراضي'),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
