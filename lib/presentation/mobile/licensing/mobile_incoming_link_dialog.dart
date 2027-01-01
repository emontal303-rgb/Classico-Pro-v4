import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/incoming_link_watcher.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

String _roleLabelAr(String role) => switch (role) {
  'admin' => 'مدير',
  'manager' => 'مشرف',
  'cashier' => 'كاشير',
  'waiter' => 'ويتر',
  _ => 'مراقب',
};

/// Touch-first Android consent modal shown automatically when the Master PC
/// sends a link request to this phone (`CountMarble` parity).
Future<void> showMobileIncomingLinkDialog(
  BuildContext context,
  WidgetRef ref,
  IncomingLinkRequest req,
) async {
  final bool hasLocalData =
      await ref.read(incomingLinkWatcherProvider.notifier).hasLocalBusinessData();
  if (!context.mounted) return;
  bool confirmWipe = !hasLocalData;
  bool busy = false;

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext ctx) => StatefulBuilder(
      builder: (BuildContext _, StateSetter setLocal) {
        final AppTokens t = AppTokens.of(ctx);
        final Color accent = t.isDark ? t.accent : t.accentStrong;
        return PopScope(
          canPop: false,
          child: AlertDialog(
            backgroundColor: t.surfaceElevated,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: accent.withValues(alpha: 0.45)),
            ),
            title: Row(
              children: <Widget>[
                AppIcons.build(AppIcons.linkIcon, size: 22, color: accent),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'طلب ربط جهاز جديد',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'هل توافق على ربط هذا الهاتف بنشاط «${req.businessName}»؟',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsetsDirectional.all(10),
                    decoration: BoxDecoration(
                      color: t.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: t.borderSubtle),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text('الاسم المسجّل: ${req.employeeName}'),
                        Text('الدور المقترح: ${_roleLabelAr(req.role)}'),
                      ],
                    ),
                  ),
                  if (hasLocalData) ...<Widget>[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsetsDirectional.all(10),
                      decoration: BoxDecoration(
                        color: t.dangerSoft,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: t.danger.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Column(
                        children: <Widget>[
                          Text(
                            'يحتوي هذا الهاتف على بيانات محلية. عند الموافقة سيتم مسحها للانضمام للنشاط الرئيسي.',
                            style: TextStyle(
                              fontSize: 12,
                              color: t.danger,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            value: confirmWipe,
                            onChanged: busy
                                ? null
                                : (bool? v) =>
                                      setLocal(() => confirmWipe = v == true),
                            title: const Text(
                              'أوافق على مسح البيانات المحلية والربط',
                              style: TextStyle(fontSize: 12.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: busy
                    ? null
                    : () async {
                        setLocal(() => busy = true);
                        final String? err = await ref
                            .read(incomingLinkWatcherProvider.notifier)
                            .reject(req);
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        if (err != null && context.mounted) {
                          ref.read(toastProvider.notifier).error(err);
                        }
                      },
                child: Text('رفض', style: TextStyle(color: t.danger)),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  backgroundColor: t.success,
                  foregroundColor: Theme.of(ctx).colorScheme.onTertiary,
                ),
                onPressed: (busy || !confirmWipe)
                    ? null
                    : () async {
                        setLocal(() => busy = true);
                        final String? err = await ref
                            .read(incomingLinkWatcherProvider.notifier)
                            .approve(req);
                        if (!ctx.mounted) return;
                        if (err == null) {
                          Navigator.of(ctx).pop();
                          if (context.mounted) {
                            ref.read(toastProvider.notifier).success(
                              'تم ربط الهاتف بنجاح وجارٍ مزامنة البيانات!',
                            );
                          }
                        } else {
                          setLocal(() => busy = false);
                          if (context.mounted) {
                            ref.read(toastProvider.notifier).error(err);
                          }
                        }
                      },
                icon: busy
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Theme.of(ctx).colorScheme.onTertiary,
                        ),
                      )
                    : AppIcons.build(
                        AppIcons.check,
                        size: 18,
                        color: Theme.of(ctx).colorScheme.onTertiary,
                      ),
                label: Text(busy ? 'جارٍ الربط...' : 'موافقة وربط'),
              ),
            ],
          ),
        );
      },
    ),
  );
}
