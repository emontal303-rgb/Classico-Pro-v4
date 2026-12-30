import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/archive/archive_models.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/printing/document_print_service.dart';
import 'package:classico_pro/core/printing/print_models.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Displays full line-item details of an archived record with crisp B&W reprint.
Future<void> showDesktopArchiveDetailDialog(
  BuildContext context,
  WidgetRef ref,
  ArchiveDetailVm detail,
) async {
  final AppTokens tokens = AppTokens.of(context);
  final StaffSession? staff = ref.read(activeStaffSessionProvider);
  await showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => AlertDialog(
      backgroundColor: tokens.surface,
      title: Row(
        children: <Widget>[
          AppIcons.build(AppIcons.archiveBox, size: 20, color: tokens.accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'تفاصيل السجل — ${detail.item.title}',
              style: Theme.of(ctx).textTheme.titleMedium,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: detail.metaPairs
                    .map(
                      (pair) => Container(
                        padding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.surfaceElevated,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: tokens.borderSubtle),
                        ),
                        child: Text(
                          '${pair.label}: ${pair.value}',
                          style: AppTypography.tabular(
                            Theme.of(ctx).textTheme.labelMedium ??
                                const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                    )
                    .toList(growable: false),
              ),
              if (detail.timeDetailLabel != null) ...<Widget>[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsetsDirectional.all(10),
                  decoration: BoxDecoration(
                    color: tokens.infoSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(detail.timeDetailLabel!),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          Money.fromPiasters(detail.timeCostPiasters).formatEgp(),
                          style: AppTypography.tabular(
                            Theme.of(ctx).textTheme.labelLarge ??
                                const TextStyle(fontSize: 13),
                          ).copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (detail.lines.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  'الأصناف والطلبات',
                  style: Theme.of(ctx).textTheme.labelLarge,
                ),
                const SizedBox(height: 6),
                for (final ArchiveDetailLine line in detail.lines)
                  Padding(
                    padding: const EdgeInsetsDirectional.symmetric(vertical: 3),
                    child: Row(
                      children: <Widget>[
                        Expanded(child: Text(line.title)),
                        Text(
                          '×${line.qtyLabel}',
                          style: AppTypography.tabular(
                            Theme.of(ctx).textTheme.labelMedium ??
                                const TextStyle(fontSize: 12),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            Money.fromPiasters(line.amountPiasters).formatEgp(),
                            style: AppTypography.tabular(
                              Theme.of(ctx).textTheme.labelMedium ??
                                  const TextStyle(fontSize: 12),
                            ).copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              const SizedBox(height: 12),
              Divider(color: tokens.borderSubtle),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    'الإجمالي',
                    style: Theme.of(ctx).textTheme.titleMedium,
                  ),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      Money.fromPiasters(detail.totalPiasters).formatEgp(),
                      style: AppTypography.tabular(
                        Theme.of(ctx).textTheme.titleMedium ??
                            const TextStyle(fontSize: 16),
                      ).copyWith(
                        color: tokens.accent,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton.icon(
          onPressed: () async {
            final ReceiptDocument doc = ReceiptDocument(
              businessName: staff?.businessName ?? 'Classico Pro',
              title: 'نسخة أرشيف — ${detail.item.tab.label}',
              referenceCode: (detail.item.id.length > 8
                      ? detail.item.id.substring(0, 8)
                      : detail.item.id)
                  .toUpperCase(),
              issuedAtLocal: detail.item.occurredAtUtc.toLocal(),
              cashierName: detail.item.actorName,
              timeDetailLabel: detail.timeDetailLabel,
              timeCostPiasters: detail.timeCostPiasters,
              lines: detail.lines
                  .map(
                    (ArchiveDetailLine l) {
                      final int q = int.tryParse(l.qtyLabel) ?? 1;
                      final int unit =
                          l.unitPricePiasters ?? (q > 0 ? l.amountPiasters ~/ q : l.amountPiasters);
                      return ReceiptLineItem(
                        name: l.title,
                        qty: q,
                        unitPricePiasters: unit,
                        totalPiasters: l.amountPiasters,
                      );
                    },
                  )
                  .toList(growable: false),
              subtotalPiasters: detail.totalPiasters,
              totalPiasters: detail.totalPiasters,
              paymentMethodLabel: detail.item.badgeLabel,
            );
            await ref.read(documentPrintServiceProvider).printReceipt(doc);
          },
          icon: AppIcons.build(AppIcons.print, size: 16, color: tokens.accent),
          label: const Text('طباعة أبيض/أسود'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('إغلاق'),
        ),
      ],
    ),
  );
}
