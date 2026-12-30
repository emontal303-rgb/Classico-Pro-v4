import 'package:classico_pro/core/archive/archive_models.dart';
import 'package:classico_pro/core/archive/archive_sql_escape.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:drift/drift.dart';

String archivePaymentLabel(String raw) => switch (raw) {
  'cash' => 'نقدي',
  'instapay' => 'إنستاباي',
  'wallet' => 'محفظة',
  'split' => 'مختلط',
  'credit' => 'آجل',
  'transferred' => 'مرحّل',
  'voided' => 'ملغى',
  _ => raw,
};

String archiveSalaryTypeLabel(String raw) => switch (raw) {
  'withdrawal' => 'مسحوبات',
  'settlement' => 'صرف راتب',
  'bonus' => 'مكافأة',
  _ => raw,
};

Future<ArchivePageResult> fetchArchiveDevices(
  AppDatabase db,
  String tenantId,
  ArchiveFilter filter,
  ArchiveKeysetCursor? cursor,
  int pageSize,
  Map<String, String> staffNames,
  Map<String, String> branchNames,
) async {
  final String q = filter.search.trim().toLowerCase();
  final List<SessionRow> rows =
      await (db.select(db.sessions)
            ..where(($SessionsTable t) {
              Expression<bool> p =
                  t.tenantId.equals(tenantId) &
                  t.deletedAt.isNull() &
                  t.status.isIn(const <String>['closed', 'voided', 'transferred']);
              if (filter.branchId != null) {
                p = p & t.branchId.equals(filter.branchId!);
              }
              if (filter.staffUserId != null) {
                p = p & t.processedByUserId.equals(filter.staffUserId!);
              }
              if (filter.pricingGroup != 'all') {
                p = p & t.pricingTypeName.equals(filter.pricingGroup);
              }
              if (filter.fromUtc != null) {
                p = p & t.createdAt.isBiggerOrEqualValue(filter.fromUtc!.toUtc());
              }
              if (filter.toUtc != null) {
                p = p & t.createdAt.isSmallerThanValue(filter.toUtc!.toUtc());
              }
              if (q.isNotEmpty) {
                final String esc = '%${escapeSqlLike(q)}%';
                p =
                    p &
                    (t.gamingDeviceName.lower().like(esc, escapeChar: r'\') |
                        t.pricingTypeName.lower().like(esc, escapeChar: r'\'));
              }
              if (cursor != null) {
                final DateTime cts = cursor.timestampUtc.toUtc();
                p =
                    p &
                    (t.createdAt.isSmallerThanValue(cts) |
                        (t.createdAt.equals(cts) &
                            t.id.isSmallerThanValue(cursor.id)));
              }
              return p;
            })
            ..orderBy(<OrderingTerm Function($SessionsTable)>[
              ($SessionsTable t) => OrderingTerm.desc(t.createdAt),
              ($SessionsTable t) => OrderingTerm.desc(t.id),
            ])
            ..limit(pageSize + 1))
          .get();

  final bool hasMore = rows.length > pageSize;
  final List<SessionRow> pageRows = hasMore ? rows.sublist(0, pageSize) : rows;
  return ArchivePageResult(
    items: pageRows
        .map(
          (SessionRow s) => ArchiveItemVm(
            id: s.id,
            tab: ArchiveTab.devices,
            occurredAtUtc: s.createdAt,
            title: s.gamingDeviceName,
            subtitle: s.pricingTypeName.isNotEmpty
                ? s.pricingTypeName
                : archivePaymentLabel(s.paymentStatus),
            branchName: branchNames[s.branchId] ?? 'الرئيسي',
            actorName: staffNames[s.processedByUserId] ?? '—',
            amountPiasters: s.totalPiasters,
            secondaryAmountPiasters: s.ordersTotalPiasters,
            durationSeconds: s.usedSeconds,
            isPositive: s.status != 'transferred',
            badgeLabel: s.status == 'voided'
                ? 'ملغى'
                : (s.status == 'transferred'
                      ? 'مرحّل'
                      : archivePaymentLabel(s.paymentStatus)),
            isVoided: s.status == 'voided',
            canReverse: s.status == 'closed',
            sourceEntityId: s.id,
            categoryKey: s.pricingTypeName,
          ),
        )
        .toList(growable: false),
    hasMore: hasMore,
    nextCursor: hasMore
        ? ArchiveKeysetCursor(
            timestampUtc: pageRows.last.createdAt,
            id: pageRows.last.id,
          )
        : null,
  );
}

Future<ArchivePageResult> fetchArchiveLounge(
  AppDatabase db,
  String tenantId,
  ArchiveFilter filter,
  ArchiveKeysetCursor? cursor,
  int pageSize,
  Map<String, String> staffNames,
  Map<String, String> branchNames,
) async {
  final String q = filter.search.trim().toLowerCase();
  final List<LoungeInvoiceRow> rows =
      await (db.select(db.loungeInvoices)
            ..where(($LoungeInvoicesTable t) {
              Expression<bool> p =
                  t.tenantId.equals(tenantId) &
                  t.deletedAt.isNull() &
                  t.status.isIn(const <String>['closed', 'voided', 'transferred']);
              if (filter.branchId != null) {
                p = p & t.branchId.equals(filter.branchId!);
              }
              if (filter.staffUserId != null) {
                p = p & t.processedByUserId.equals(filter.staffUserId!);
              }
              if (filter.fromUtc != null) {
                p = p & t.createdAt.isBiggerOrEqualValue(filter.fromUtc!.toUtc());
              }
              if (filter.toUtc != null) {
                p = p & t.createdAt.isSmallerThanValue(filter.toUtc!.toUtc());
              }
              if (q.isNotEmpty) {
                final String esc = '%${escapeSqlLike(q)}%';
                p = p & t.tableLabel.lower().like(esc, escapeChar: r'\');
              }
              if (cursor != null) {
                final DateTime cts = cursor.timestampUtc.toUtc();
                p =
                    p &
                    (t.createdAt.isSmallerThanValue(cts) |
                        (t.createdAt.equals(cts) &
                            t.id.isSmallerThanValue(cursor.id)));
              }
              return p;
            })
            ..orderBy(<OrderingTerm Function($LoungeInvoicesTable)>[
              ($LoungeInvoicesTable t) => OrderingTerm.desc(t.createdAt),
              ($LoungeInvoicesTable t) => OrderingTerm.desc(t.id),
            ])
            ..limit(pageSize + 1))
          .get();

  final bool hasMore = rows.length > pageSize;
  final List<LoungeInvoiceRow> pageRows = hasMore
      ? rows.sublist(0, pageSize)
      : rows;
  return ArchivePageResult(
    items: pageRows
        .map(
          (LoungeInvoiceRow inv) => ArchiveItemVm(
            id: inv.id,
            tab: ArchiveTab.lounge,
            occurredAtUtc: inv.createdAt,
            title: inv.tableLabel,
            subtitle: archivePaymentLabel(inv.paymentStatus),
            branchName: branchNames[inv.branchId] ?? 'الرئيسي',
            actorName: staffNames[inv.processedByUserId] ?? '—',
            amountPiasters: inv.totalPiasters,
            isPositive: inv.status != 'transferred',
            badgeLabel: inv.status == 'voided'
                ? 'ملغى'
                : (inv.status == 'transferred'
                      ? 'مرحّل'
                      : archivePaymentLabel(inv.paymentStatus)),
            isVoided: inv.status == 'voided',
            canReverse: inv.status == 'closed',
            sourceEntityId: inv.id,
          ),
        )
        .toList(growable: false),
    hasMore: hasMore,
    nextCursor: hasMore
        ? ArchiveKeysetCursor(
            timestampUtc: pageRows.last.createdAt,
            id: pageRows.last.id,
          )
        : null,
  );
}

Future<ArchivePageResult> fetchArchiveCustomers(
  AppDatabase db,
  String tenantId,
  ArchiveFilter filter,
  ArchiveKeysetCursor? cursor,
  int pageSize,
  Map<String, String> staffNames,
  Map<String, String> branchNames,
) async {
  final String q = filter.search.trim().toLowerCase();
  final List<CustomerRow> customers = await (db.select(
    db.customers,
  )..where(($CustomersTable t) => t.tenantId.equals(tenantId))).get();
  final Map<String, String> customerNames = <String, String>{
    for (final CustomerRow c in customers) c.id: c.name,
  };
  final List<String> matchingIds = q.isEmpty
      ? const <String>[]
      : customers
            .where((CustomerRow c) => c.name.toLowerCase().contains(q))
            .map((CustomerRow c) => c.id)
            .toList(growable: false);

  final List<CustomerLedgerRow> rows =
      await (db.select(db.customerLedger)
            ..where(($CustomerLedgerTable t) {
              Expression<bool> p = t.tenantId.equals(tenantId);
              if (filter.branchId != null) {
                p = p & t.branchId.equals(filter.branchId!);
              }
              if (filter.staffUserId != null) {
                p = p & t.processedByUserId.equals(filter.staffUserId!);
              }
              if (filter.fromUtc != null) {
                p = p & t.postedAt.isBiggerOrEqualValue(filter.fromUtc!.toUtc());
              }
              if (filter.toUtc != null) {
                p = p & t.postedAt.isSmallerThanValue(filter.toUtc!.toUtc());
              }
              if (q.isNotEmpty) {
                final String esc = '%${escapeSqlLike(q)}%';
                Expression<bool> match =
                    t.description.lower().like(esc, escapeChar: r'\');
                if (matchingIds.isNotEmpty) {
                  match = match | t.customerId.isIn(matchingIds);
                }
                p = p & match;
              }
              if (cursor != null) {
                final DateTime cts = cursor.timestampUtc.toUtc();
                p =
                    p &
                    (t.postedAt.isSmallerThanValue(cts) |
                        (t.postedAt.equals(cts) &
                            t.id.isSmallerThanValue(cursor.id)));
              }
              return p;
            })
            ..orderBy(<OrderingTerm Function($CustomerLedgerTable)>[
              ($CustomerLedgerTable t) => OrderingTerm.desc(t.postedAt),
              ($CustomerLedgerTable t) => OrderingTerm.desc(t.id),
            ])
            ..limit(pageSize + 1))
          .get();

  final bool hasMore = rows.length > pageSize;
  final List<CustomerLedgerRow> pageRows = hasMore
      ? rows.sublist(0, pageSize)
      : rows;
  return ArchivePageResult(
    items: pageRows
        .map(
          (CustomerLedgerRow row) => ArchiveItemVm(
            id: row.id,
            tab: ArchiveTab.customers,
            occurredAtUtc: row.postedAt,
            title: customerNames[row.customerId] ?? 'عميل',
            subtitle: row.description,
            branchName: branchNames[row.branchId] ?? 'الرئيسي',
            actorName: staffNames[row.processedByUserId] ?? '—',
            amountPiasters: row.amountPiasters.abs(),
            secondaryAmountPiasters: row.runningBalancePiasters,
            isPositive: row.entryType == 'payment',
            badgeLabel: switch (row.entryType) {
              'payment' => 'سداد',
              'debt_session' => 'دين جهاز',
              'debt_lounge' => 'دين صالة',
              'debt_order' => 'دين طلب',
              'opening_balance' => 'رصيد افتتاحي',
              'reversal' => 'عكس قيد',
              _ => row.entryType,
            },
            isVoided: row.entryType == 'reversal',
            canReverse: false,
            sourceEntityId: row.sourceEntityId,
          ),
        )
        .toList(growable: false),
    hasMore: hasMore,
    nextCursor: hasMore
        ? ArchiveKeysetCursor(
            timestampUtc: pageRows.last.postedAt,
            id: pageRows.last.id,
          )
        : null,
  );
}
