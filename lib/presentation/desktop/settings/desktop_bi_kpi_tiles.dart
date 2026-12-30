import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:flutter/material.dart';

class BiKpiTile extends StatelessWidget {
  const BiKpiTile({
    super.key,
    required this.label,
    required this.piasters,
    required this.color,
    required this.bg,
  });

  final String label;
  final int piasters;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsetsDirectional.all(12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(label, style: TextStyle(fontSize: 12, color: color)),
          const SizedBox(height: 2),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              Money.fromPiasters(piasters).formatEgp(),
              style: AppTypography.tabular(
                TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: color),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class BiMiniKpi extends StatelessWidget {
  const BiMiniKpi({
    super.key,
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: <Widget>[
        Text(
          label,
          style: TextStyle(fontSize: 11, color: AppTokens.of(context).textMuted),
        ),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Text(
            value,
            style: AppTypography.tabular(
              TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: color),
            ),
          ),
        ),
      ],
    ),
  );
}
