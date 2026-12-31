import 'package:classico_pro/core/accounting/business_clock.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/settings/analytics_models.dart';
import 'package:drift/drift.dart';

/// Peak hours grouped strictly in **`Africa/Cairo`** wall-clock hour (0..23)
/// across closed, non-deleted sessions.
Future<List<BiLabeledValue>> loadBiPeakHours(
  AppDatabase db,
  String tenantId,
  String fromTs,
  String toTs,
  String? branchId,
) async {
  final String branchSql = branchId != null ? ' AND branch_id = ?' : '';
  final List<Variable<Object>> vars = <Variable<Object>>[
    Variable.withString(tenantId),
    Variable.withString(fromTs),
    Variable.withString(toTs),
    if (branchId != null) Variable.withString(branchId),
  ];
  final DateTime? fromDt = DateTime.tryParse(fromTs)?.toUtc();
  final DateTime? toDt = DateTime.tryParse(toTs)?.toUtc();
  final bool singleYear =
      fromDt != null &&
      toDt != null &&
      fromDt.year == toDt.subtract(const Duration(microseconds: 1)).year;
  final List<int> counts = List<int>.filled(24, 0);
  final List<int> revs = List<int>.filled(24, 0);

  if (singleYear) {
    final int y = fromDt.year;
    final DateTime aprLast = DateTime.utc(y, 5, 0);
    final DateTime dstStartUtc = DateTime.utc(y, 4, aprLast.day - ((aprLast.weekday - DateTime.friday + 7) % 7))
        .subtract(const Duration(hours: 2));
    final DateTime octLast = DateTime.utc(y, 11, 0);
    final DateTime dstEndUtc = DateTime.utc(y, 10, octLast.day - ((octLast.weekday - DateTime.thursday + 7) % 7))
        .add(const Duration(hours: 21));
    final List<QueryRow> rows = await db
        .customSelect(
          'SELECT (CAST(strftime(\'%H\', start_time_utc) AS INTEGER) + '
          '  CASE WHEN start_time_utc >= ? AND start_time_utc < ? THEN 3 ELSE 2 END) % 24 AS hr, '
          'COUNT(*) AS cnt, COALESCE(SUM(total_piasters), 0) AS rev '
          'FROM sessions WHERE tenant_id = ? AND deleted_at IS NULL '
          "AND status = 'closed' AND created_at >= ? AND created_at < ?$branchSql "
          'GROUP BY hr;',
          variables: <Variable<Object>>[
            Variable.withString(dstStartUtc.toIso8601String()),
            Variable.withString(dstEndUtc.toIso8601String()),
            Variable.withString(tenantId),
            Variable.withString(fromTs),
            Variable.withString(toTs),
            if (branchId != null) Variable.withString(branchId),
          ],
        )
        .get();
    for (final QueryRow r in rows) {
      final int hr = (r.readNullable<int>('hr') ?? 0).clamp(0, 23);
      counts[hr] = r.read<int>('cnt');
      revs[hr] = r.read<int>('rev');
    }
  } else {
    final List<QueryRow> rows = await db
        .customSelect(
          'SELECT substr(start_time_utc, 1, 13) AS yh, COUNT(*) AS cnt, COALESCE(SUM(total_piasters), 0) AS rev '
          'FROM sessions WHERE tenant_id = ? AND deleted_at IS NULL '
          "AND status = 'closed' AND created_at >= ? AND created_at < ?$branchSql "
          'GROUP BY yh;',
          variables: vars,
        )
        .get();
    for (final QueryRow r in rows) {
      final DateTime? utc = DateTime.tryParse('${r.read<String>('yh')}:00:00Z');
      final int hr = utc == null ? 0 : BusinessClock.toCairoWallTime(utc).hour;
      counts[hr] += r.read<int>('cnt');
      revs[hr] += r.read<int>('rev');
    }
  }
  return List<BiLabeledValue>.generate(
    24,
    (int h) {
      final int h12 = h % 12 == 0 ? 12 : h % 12;
      final String period = h < 12 ? 'ص' : 'م';
      return BiLabeledValue(
        label: '$h12 $period',
        primaryPiasters: revs[h],
        count: counts[h],
      );
    },
  );
}

/// Top sold items strictly joined to **closed, non-deleted** parent sessions
/// and lounge invoices, honoring optional [branchId].
Future<({List<BiLabeledValue> top7, List<String> allNames})> loadBiItems(
  AppDatabase db,
  String tenantId,
  String fromTs,
  String toTs, {
  String? branchId,
}) async {
  final String psBranch = branchId != null ? ' AND s.branch_id = ?' : '';
  final String lgBranch = branchId != null ? ' AND li.branch_id = ?' : '';
  final List<QueryRow> rows = await db
      .customSelect(
        'SELECT name, SUM(qty) AS qty, SUM(rev) AS rev FROM ('
        '  SELECT so.item_name_snapshot AS name, so.qty AS qty, so.total_piasters AS rev '
        '  FROM session_orders so '
        '  INNER JOIN sessions s ON s.id = so.session_id AND s.tenant_id = so.tenant_id '
        "  WHERE so.tenant_id = ? AND so.deleted_at IS NULL AND s.deleted_at IS NULL AND s.status = 'closed' "
        '    AND so.created_at >= ? AND so.created_at < ?$psBranch '
        '  UNION ALL '
        '  SELECT lii.item_name_snapshot AS name, lii.qty AS qty, lii.total_piasters AS rev '
        '  FROM lounge_invoice_items lii '
        '  INNER JOIN lounge_invoices li ON li.id = lii.lounge_invoice_id AND li.tenant_id = lii.tenant_id '
        "  WHERE lii.tenant_id = ? AND lii.deleted_at IS NULL AND li.deleted_at IS NULL AND li.status = 'closed' "
        '    AND lii.created_at >= ? AND lii.created_at < ?$lgBranch '
        ') GROUP BY name ORDER BY rev DESC LIMIT 100;',
        variables: <Variable<Object>>[
          Variable.withString(tenantId),
          Variable.withString(fromTs),
          Variable.withString(toTs),
          if (branchId != null) Variable.withString(branchId),
          Variable.withString(tenantId),
          Variable.withString(fromTs),
          Variable.withString(toTs),
          if (branchId != null) Variable.withString(branchId),
        ],
      )
      .get();
  final List<BiLabeledValue> all = rows
      .map(
        (QueryRow r) => BiLabeledValue(
          label: r.read<String>('name'),
          primaryPiasters: r.read<int>('rev'),
          count: r.read<int>('qty'),
        ),
      )
      .toList(growable: false);
  return (
    top7: all.take(7).toList(growable: false),
    allNames: all.map((BiLabeledValue e) => e.label).toList(growable: false),
  );
}

/// Single-item inquiry joined to closed parent bills and bucketed by
/// **`Africa/Cairo`** business date (newest 31 active days).
Future<BiSingleItemInquiry> loadBiSingleItem(
  AppDatabase db,
  String tenantId,
  String fromTs,
  String toTs,
  String itemName, {
  String? branchId,
}) async {
  final String psBranch = branchId != null ? ' AND s.branch_id = ?' : '';
  final String lgBranch = branchId != null ? ' AND li.branch_id = ?' : '';
  final List<QueryRow> rows = await db
      .customSelect(
        'SELECT ts, ps_qty, lg_qty, ps_rev, lg_rev FROM ('
        '  SELECT so.created_at AS ts, so.qty AS ps_qty, 0 AS lg_qty, so.total_piasters AS ps_rev, 0 AS lg_rev '
        '  FROM session_orders so '
        '  INNER JOIN sessions s ON s.id = so.session_id AND s.tenant_id = so.tenant_id '
        "  WHERE so.tenant_id = ? AND so.deleted_at IS NULL AND s.deleted_at IS NULL AND s.status = 'closed' "
        '    AND so.item_name_snapshot = ? AND so.created_at >= ? AND so.created_at < ?$psBranch '
        '  UNION ALL '
        '  SELECT lii.created_at AS ts, 0 AS ps_qty, lii.qty AS lg_qty, 0 AS ps_rev, lii.total_piasters AS lg_rev '
        '  FROM lounge_invoice_items lii '
        '  INNER JOIN lounge_invoices li ON li.id = lii.lounge_invoice_id AND li.tenant_id = lii.tenant_id '
        "  WHERE lii.tenant_id = ? AND lii.deleted_at IS NULL AND li.deleted_at IS NULL AND li.status = 'closed' "
        '    AND lii.item_name_snapshot = ? AND lii.created_at >= ? AND lii.created_at < ?$lgBranch '
        ');',
        variables: <Variable<Object>>[
          Variable.withString(tenantId),
          Variable.withString(itemName),
          Variable.withString(fromTs),
          Variable.withString(toTs),
          if (branchId != null) Variable.withString(branchId),
          Variable.withString(tenantId),
          Variable.withString(itemName),
          Variable.withString(fromTs),
          Variable.withString(toTs),
          if (branchId != null) Variable.withString(branchId),
        ],
      )
      .get();

  final Map<String, ({int pq, int lq, int pr, int lr})> byDay =
      <String, ({int pq, int lq, int pr, int lr})>{};
  int psQty = 0, lgQty = 0, psRev = 0, lgRev = 0;
  for (final QueryRow r in rows) {
    final DateTime? utc = DateTime.tryParse(r.read<String>('ts'));
    final String dayKey = utc == null
        ? r.read<String>('ts').substring(0, 10)
        : BusinessClock.businessDateKey(utc);
    final int pq = r.read<int>('ps_qty');
    final int lq = r.read<int>('lg_qty');
    final int pr = r.read<int>('ps_rev');
    final int lr = r.read<int>('lg_rev');
    psQty += pq;
    lgQty += lq;
    psRev += pr;
    lgRev += lr;
    final prev = byDay[dayKey];
    byDay[dayKey] = (
      pq: (prev?.pq ?? 0) + pq,
      lq: (prev?.lq ?? 0) + lq,
      pr: (prev?.pr ?? 0) + pr,
      lr: (prev?.lr ?? 0) + lr,
    );
  }
  final List<String> sortedDays = byDay.keys.toList()..sort();
  final List<String> recent = sortedDays.length > 31
      ? sortedDays.sublist(sortedDays.length - 31)
      : sortedDays;
  return BiSingleItemInquiry(
    itemName: itemName,
    totalQty: psQty + lgQty,
    totalRevenuePiasters: psRev + lgRev,
    psQty: psQty,
    loungeQty: lgQty,
    psRevenuePiasters: psRev,
    loungeRevenuePiasters: lgRev,
    dailySeries: recent
        .map(
          (String dt) => BiSingleItemDailyPoint(
            dateLabel: dt.length >= 10 ? dt.substring(5) : dt,
            psQty: byDay[dt]!.pq,
            loungeQty: byDay[dt]!.lq,
            psRevenuePiasters: byDay[dt]!.pr,
            loungeRevenuePiasters: byDay[dt]!.lr,
          ),
        )
        .toList(growable: false),
  );
}

Future<List<BiLabeledValue>> loadBiStaffPerformance(
  AppDatabase db,
  String tenantId,
  String fromTs,
  String toTs,
  String? branchId,
) async {
  final String branchSql = branchId != null ? ' AND branch_id = ?' : '';
  final List<Variable<Object>> vars = <Variable<Object>>[
    Variable.withString(tenantId),
    Variable.withString(fromTs),
    Variable.withString(toTs),
    if (branchId != null) Variable.withString(branchId),
    Variable.withString(tenantId),
    Variable.withString(fromTs),
    Variable.withString(toTs),
    if (branchId != null) Variable.withString(branchId),
  ];
  final List<QueryRow> rows = await db
      .customSelect(
        "SELECT COALESCE(NULLIF(u.display_name, ''), u.username, '—') AS sname, "
        'SUM(t.rev) AS rev, SUM(t.cnt) AS cnt FROM ('
        "  SELECT processed_by_user_id AS uid, total_piasters AS rev, 1 AS cnt FROM sessions WHERE tenant_id = ? AND deleted_at IS NULL AND status = 'closed' AND created_at >= ? AND created_at < ?$branchSql "
        '  UNION ALL '
        "  SELECT processed_by_user_id AS uid, total_piasters AS rev, 1 AS cnt FROM lounge_invoices WHERE tenant_id = ? AND deleted_at IS NULL AND status = 'closed' AND created_at >= ? AND created_at < ?$branchSql "
        ') t LEFT JOIN users u ON u.id = t.uid '
        'GROUP BY t.uid, sname ORDER BY rev DESC LIMIT 10;',
        variables: vars,
      )
      .get();
  return rows
      .map(
        (QueryRow r) => BiLabeledValue(
          label: r.read<String>('sname'),
          primaryPiasters: r.read<int>('rev'),
          count: r.read<int>('cnt'),
        ),
      )
      .toList(growable: false);
}
