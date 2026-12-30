import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/archive/archive_controller.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/printing/document_print_service.dart';
import 'package:classico_pro/core/printing/print_models.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Displays full line-item details of an archived record in a scrollable
/// bottom sheet with B&W reprint and confirmed admin-only reversal.
Future<void> showMobileArchiveDetailSheet({
  required BuildContext context,
  required WidgetRef ref,
  required ArchiveItemVm item,
  required ArchiveDetailVm detail,
  required bool canReverse,
}) async {
  final AppTokens tokens = AppTokens.of(context);
  final StaffSession? staff = ref.read(activeStaffSessionProvider);
  final Color accentFg = tokens.isDark ? tokens.accent : tokens.accentStrong;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (BuildContext ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(item.title, style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 8),
            for (final p in detail.metaPairs)
              Padding(
                padding: const EdgeInsetsDirectional.symmetric(vertical: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Expanded(
                      child: Text(p.label, style: TextStyle(color: tokens.textMuted)),
                    ),
                    Flexible(
                      child: Text(
                        p.value,
                        textAlign: TextAlign.end,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            if (detail.timeDetailLabel != null) ...<Widget>[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Expanded(child: Text(detail.timeDetailLabel!)),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      Money.fromPiasters(detail.timeCostPiasters).formatEgp(),
                      style: AppTypography.tabular(
                        const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (detail.lines.isNotEmpty) ...<Widget>[
              const Divider(),
              for (final ArchiveDetailLine l in detail.lines)
                Padding(
                  padding: const EdgeInsetsDirectional.symmetric(vertical: 2),
                  child: Row(
                    children: <Widget>[
                      Expanded(child: Text('${l.title} ×${l.qtyLabel}')),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          Money.fromPiasters(l.amountPiasters).formatEgp(),
                          style: AppTypography.tabular(
                            const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            const Divider(),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                const Text('الإجمالي', style: TextStyle(fontWeight: FontWeight.w800)),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    Money.fromPiasters(detail.totalPiasters).formatEgp(),
                    style: AppTypography.tabular(
                      TextStyle(fontWeight: FontWeight.w800, color: accentFg),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: FilledButton.icon(
                      onPressed: () async {
                        final doc = ReceiptDocument(
                          businessName: staff?.businessName ?? 'Classico Pro',
                          title: 'نسخة أرشيف — ${item.tab.label}',
                          referenceCode: (item.id.length > 8
                                  ? item.id.substring(0, 8)
                                  : item.id)
                              .toUpperCase(),
                          issuedAtLocal: item.occurredAtUtc.toLocal(),
                          cashierName: item.actorName,
                          timeDetailLabel: detail.timeDetailLabel,
                          timeCostPiasters: detail.timeCostPiasters,
                          lines: detail.lines.map((ArchiveDetailLine l) {
                            final int q = int.tryParse(l.qtyLabel) ?? 1;
                            final int unit =
                                l.unitPricePiasters ??
                                (q > 0 ? l.amountPiasters ~/ q : l.amountPiasters);
                            return ReceiptLineItem(
                              name: l.title,
                              qty: q,
                              unitPricePiasters: unit,
                              totalPiasters: l.amountPiasters,
                            );
                          }).toList(growable: false),
                          subtotalPiasters: detail.totalPiasters,
                          totalPiasters: detail.totalPiasters,
                          paymentMethodLabel: item.badgeLabel,
                        );
                        await ref
                            .read(documentPrintServiceProvider)
                            .printReceipt(doc);
                      },
                      icon: AppIcons.build(
                        AppIcons.print,
                        size: 18,
                        color: tokens.onAccent,
                      ),
                      label: const Text('طباعة'),
                    ),
                  ),
                ),
                if (canReverse && item.canReverse) ...<Widget>[
                  const SizedBox(width: 8),
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton(
                        onPressed: () async {
                          Navigator.of(ctx).pop();
                          if (!context.mounted) return;
                          final bool? ok = await showDialog<bool>(
                            context: context,
                            builder: (BuildContext dCtx) => AlertDialog(
                              title: const Text('تأكيد القيد العكسي'),
                              content: Text('هل تريد إلغاء «${item.title}» بقيد عكسي؟'),
                              actions: <Widget>[
                                TextButton(
                                  onPressed: () => Navigator.of(dCtx).pop(false),
                                  child: const Text('تراجع'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.of(dCtx).pop(true),
                                  child: const Text('تأكيد'),
                                ),
                              ],
                            ),
                          );
                          if (ok != true || !context.mounted) return;
                          final String? err = await ref
                              .read(archiveProvider.notifier)
                              .reverseItem(item: item, reason: 'إلغاء من الهاتف');
                          if (!context.mounted) return;
                          if (err != null) {
                            ref.read(toastProvider.notifier).error(err);
                          } else {
                            ref
                                .read(toastProvider.notifier)
                                .success('تم تنفيذ القيد العكسي.');
                          }
                        },
                        child: Text(
                          'عكس القيد',
                          style: TextStyle(color: tokens.danger),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
