import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/settings/analytics_models.dart';
import 'package:drift/drift.dart';

/// Per-device revenue & session count (`sessions` closed, non-deleted).
Future<List<BiLabeledValue>> loadBiDevicesUsage(
  AppDatabase db,
  String tenantId,
  String fromTs,
  String toTs,
  String? branchId,
) async {
  final String branchSql = branchId != null ? ' AND s.branch_id = ?' : '';
  final List<QueryRow> rows = await db
      .customSelect(
        'SELECT COALESCE(d.name, s.gaming_device_name) AS dname, '
        'COUNT(*) AS cnt, '
        'COALESCE(SUM(s.total_piasters), 0) AS rev, '
        'COALESCE(SUM(s.used_seconds), 0) AS secs '
        'FROM sessions s LEFT JOIN gaming_devices d ON d.id = s.gaming_device_id '
        "WHERE s.tenant_id = ? AND s.deleted_at IS NULL AND s.status = 'closed' "
        'AND s.created_at >= ? AND s.created_at < ?$branchSql '
        'GROUP BY s.gaming_device_id, d.name, s.gaming_device_name ORDER BY rev DESC LIMIT 10;',
        variables: <Variable<Object>>[
          Variable.withString(tenantId),
          Variable.withString(fromTs),
          Variable.withString(toTs),
          if (branchId != null) Variable.withString(branchId),
        ],
      )
      .get();
  return rows
      .map(
        (QueryRow r) => BiLabeledValue(
          label: r.read<String>('dname'),
          primaryPiasters: r.read<int>('rev'),
          secondaryPiasters: r.read<int>('secs') ~/ 60,
          count: r.read<int>('cnt'),
        ),
      )
      .toList(growable: false);
}

/// Sales grouped by Arabic weekday order (السبت → الجمعة).
Future<List<BiLabeledValue>> loadBiWeekdaySales(
  AppDatabase db,
  String tenantId,
  String fromIso,
  String toIso,
  String? branchId,
) async {
  final String branchSql = branchId != null ? ' AND branch_id = ?' : '';
  final List<QueryRow> rows = await db
      .customSelect(
        "SELECT CAST(strftime('%w', summary_date) AS INTEGER) AS dow, "
        'COUNT(*) AS days_cnt, '
        'COALESCE(SUM(ps_revenue_piasters + lounge_revenue_piasters + tournament_revenue_piasters), 0) AS sales '
        'FROM daily_financial_summaries '
        'WHERE tenant_id = ? AND summary_date >= ? AND summary_date < ?$branchSql '
        'GROUP BY dow;',
        variables: <Variable<Object>>[
          Variable.withString(tenantId),
          Variable.withString(fromIso),
          Variable.withString(toIso),
          if (branchId != null) Variable.withString(branchId),
        ],
      )
      .get();
  final List<int> totals = List<int>.filled(7, 0);
  final List<int> counts = List<int>.filled(7, 0);
  for (final QueryRow r in rows) {
    final int dow = r.read<int>('dow');
    if (dow >= 0 && dow < 7) {
      totals[dow] = r.read<int>('sales');
      counts[dow] = r.read<int>('days_cnt');
    }
  }
  const List<({int dow, String label})> order = <({int dow, String label})>[
    (dow: 6, label: 'السبت'),
    (dow: 0, label: 'الأحد'),
    (dow: 1, label: 'الاثنين'),
    (dow: 2, label: 'الثلاثاء'),
    (dow: 3, label: 'الأربعاء'),
    (dow: 4, label: 'الخميس'),
    (dow: 5, label: 'الجمعة'),
  ];
  return order
      .map(
        (e) => BiLabeledValue(
          label: e.label,
          primaryPiasters: totals[e.dow],
          count: counts[e.dow],
        ),
      )
      .toList(growable: false);
}

/// Daily PlayStation vs Lounge revenue for the last 14 active business dates.
Future<List<BiLabeledValue>> loadBiPsVsLounge14d(
  AppDatabase db,
  String tenantId,
  String? branchId,
) async {
  final String branchSql = branchId != null ? ' AND branch_id = ?' : '';
  final List<QueryRow> rows = await db
      .customSelect(
        'SELECT summary_date, '
        'COALESCE(SUM(ps_revenue_piasters), 0) AS ps, '
        'COALESCE(SUM(lounge_revenue_piasters), 0) AS lounge '
        'FROM daily_financial_summaries WHERE tenant_id = ?$branchSql '
        'GROUP BY summary_date ORDER BY summary_date DESC LIMIT 14;',
        variables: <Variable<Object>>[
          Variable.withString(tenantId),
          if (branchId != null) Variable.withString(branchId),
        ],
      )
      .get();
  return rows.reversed
      .map((QueryRow r) {
        final String d = r.read<String>('summary_date');
        return BiLabeledValue(
          label: d.length >= 10 ? d.substring(5) : d,
          primaryPiasters: r.read<int>('ps'),
          secondaryPiasters: r.read<int>('lounge'),
        );
      })
      .toList(growable: false);
}

/// Menu item sale price vs recipe BOM cost (`primary = price`, `secondary = cost`).
Future<List<BiLabeledValue>> loadBiItemMargins(
  AppDatabase db,
  String tenantId,
) async {
  final List<QueryRow> rows = await db
      .customSelect(
        'SELECT m.name, m.sale_price_piasters AS price, '
        'CAST(COALESCE(SUM(ri.qty_base_units * ing.wac_cost_piasters_per_unit), 0) / 100000000 AS INTEGER) AS cost '
        'FROM menu_items m '
        'LEFT JOIN recipes r ON r.menu_item_id = m.id AND r.deleted_at IS NULL '
        'LEFT JOIN recipe_items ri ON ri.recipe_id = r.id AND ri.deleted_at IS NULL '
        'LEFT JOIN raw_ingredients ing ON ing.id = ri.raw_ingredient_id AND ing.deleted_at IS NULL '
        'WHERE m.tenant_id = ? AND m.deleted_at IS NULL AND m.sale_price_piasters > 0 '
        'GROUP BY m.id, m.name, m.sale_price_piasters '
        'ORDER BY (m.sale_price_piasters - cost) DESC LIMIT 8;',
        variables: <Variable<Object>>[Variable.withString(tenantId)],
      )
      .get();
  return rows
      .map(
        (QueryRow r) => BiLabeledValue(
          label: r.read<String>('name'),
          primaryPiasters: r.read<int>('price'),
          secondaryPiasters: r.read<int>('cost'),
        ),
      )
      .toList(growable: false);
}
