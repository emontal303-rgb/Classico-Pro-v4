import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/printing/print_models.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:flutter/material.dart';

/// Shared itemized checkout summary for Desktop Gaming Rooms & Lounge POS:
/// - Optional Gaming Device time block (duration, rate, time total)
/// - Full itemized orders list (`name` × `qty` × `unitPrice` = `lineTotal`)
/// - Dedicated Orders Subtotal
/// - Highlighted Grand Total band
class DesktopCheckoutBreakdown extends StatelessWidget {
  const DesktopCheckoutBreakdown({
    super.key,
    required this.orders,
    required this.ordersTotalPiasters,
    required this.grandTotalPiasters,
    required this.accentColor,
    required this.accentSoftColor,
    this.deviceName,
    this.durationLabel,
    this.hourlyRatePiasters,
    this.timeCostPiasters = 0,
  });

  final String? deviceName;
  final String? durationLabel;
  final int? hourlyRatePiasters;
  final int timeCostPiasters;
  final List<ReceiptLineItem> orders;
  final int ordersTotalPiasters;
  final int grandTotalPiasters;
  final Color accentColor;
  final Color accentSoftColor;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final bool hasTime = deviceName != null && durationLabel != null;

    return Container(
      padding: const EdgeInsetsDirectional.all(14),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (hasTime) ...<Widget>[
            _SectionHeader(
              icon: AppIcons.gamepadActive,
              title: 'حساب وقت الجهاز',
              color: accentColor,
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: 10,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                color: tokens.surfaceElevated,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tokens.borderSubtle),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          deviceName!,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          'المدة: $durationLabel'
                          '${hourlyRatePiasters != null ? ' · سعر الساعة: ${Money.fromPiasters(hourlyRatePiasters!).formatEgp()}' : ''}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      Money.fromPiasters(timeCostPiasters).formatEgp(),
                      style: AppTypography.tabular(
                        const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ).copyWith(color: tokens.textPrimary),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          _SectionHeader(
            icon: AppIcons.shoppingCart,
            title: 'تفريدة الطلبات (${orders.length})',
            color: tokens.info,
          ),
          const SizedBox(height: 6),
          if (orders.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: tokens.surfaceElevated,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tokens.borderSubtle),
              ),
              alignment: Alignment.center,
              child: Text(
                'لا توجد طلبات مضافة على هذه الفاتورة',
                style: TextStyle(fontSize: 12, color: tokens.textSecondary),
              ),
            )
          else
            Container(
              decoration: BoxDecoration(
                color: tokens.surfaceElevated,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tokens.borderSubtle),
              ),
              child: Column(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      10,
                      7,
                      10,
                      5,
                    ),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          flex: 5,
                          child: Text(
                            'الصنف',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: tokens.textSecondary,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 44,
                          child: Text(
                            'الكمية',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: tokens.textSecondary,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 68,
                          child: Text(
                            'السعر',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: tokens.textSecondary,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 78,
                          child: Text(
                            'الإجمالي',
                            textAlign: TextAlign.end,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: tokens.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: tokens.borderSubtle),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 165),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: orders.length,
                      separatorBuilder: (_, _) =>
                          Divider(height: 1, color: tokens.borderSubtle),
                      itemBuilder: (BuildContext _, int i) {
                        final ReceiptLineItem line = orders[i];
                        return Padding(
                          padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                flex: 5,
                                child: Text(
                                  line.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 44,
                                child: Text(
                                  '${line.qty}',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.tabular(
                                    const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 68,
                                child: Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: Text(
                                    Money.fromPiasters(
                                      line.unitPricePiasters,
                                    ).formatEgp(withCurrency: false),
                                    textAlign: TextAlign.center,
                                    style: AppTypography.tabular(
                                      TextStyle(
                                        fontSize: 12,
                                        color: tokens.textSecondary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 78,
                                child: Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: Text(
                                    Money.fromPiasters(
                                      line.totalPiasters,
                                    ).formatEgp(withCurrency: false),
                                    textAlign: TextAlign.end,
                                    style: AppTypography.tabular(
                                      const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  Divider(height: 1, color: tokens.borderSubtle),
                  Padding(
                    padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: Row(
                      children: <Widget>[
                        Text(
                          'إجمالي الطلبات',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: tokens.textSecondary,
                          ),
                        ),
                        const Spacer(),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            Money.fromPiasters(ordersTotalPiasters).formatEgp(),
                            style: AppTypography.tabular(
                              const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ).copyWith(color: tokens.info),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          // Prominent Grand Total Band
          Container(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 14,
              vertical: 11,
            ),
            decoration: BoxDecoration(
              color: accentSoftColor,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: accentColor.withValues(alpha: 0.45)),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'الإجمالي النهائي الكلي',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    Money.fromPiasters(grandTotalPiasters).formatEgp(),
                    style: AppTypography.tabular(
                      Theme.of(context).textTheme.titleLarge ??
                          const TextStyle(fontSize: 20),
                    ).copyWith(
                      color: accentColor,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.icon,
    required this.title,
    required this.color,
  });

  final AppIcon icon;
  final String title;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        AppIcons.build(icon, size: 15, color: color),
        const SizedBox(width: 6),
        Text(
          title,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ],
    );
  }
}
