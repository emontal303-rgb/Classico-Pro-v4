import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/printing/report_excel_builder.dart';
import 'package:classico_pro/core/printing/report_pdf_builder.dart';

class ReportFilter {
  const ReportFilter({
    this.fromUtc,
    this.toUtc,
    this.section = 'all',
    this.pricingGroup = 'all',
    this.staffUserId,
    this.branchId,
    this.search = '',
  });

  final DateTime? fromUtc;
  final DateTime? toUtc;
  final String section;
  final String pricingGroup;
  final String? staffUserId;
  final String? branchId;
  final String search;

  ReportFilter copyWith({
    DateTime? fromUtc,
    bool clearFrom = false,
    DateTime? toUtc,
    bool clearTo = false,
    String? section,
    String? pricingGroup,
    String? staffUserId,
    bool clearStaff = false,
    String? branchId,
    bool clearBranch = false,
    String? search,
  }) => ReportFilter(
    fromUtc: clearFrom ? null : (fromUtc ?? this.fromUtc),
    toUtc: clearTo ? null : (toUtc ?? this.toUtc),
    section: section ?? this.section,
    pricingGroup: pricingGroup ?? this.pricingGroup,
    staffUserId: clearStaff ? null : (staffUserId ?? this.staffUserId),
    branchId: clearBranch ? null : (branchId ?? this.branchId),
    search: search ?? this.search,
  );
}

class ReportStatementRowVm {
  const ReportStatementRowVm({
    required this.id,
    required this.occurredAtUtc,
    required this.sectionLabel,
    required this.description,
    required this.actorName,
    required this.branchName,
    required this.signedAmountPiasters,
    required this.runningBalancePiasters,
  });

  final String id;
  final DateTime occurredAtUtc;
  final String sectionLabel;
  final String description;
  final String actorName;
  final String branchName;
  final int signedAmountPiasters;
  final int runningBalancePiasters;
}

class ReportSummaryResult {
  const ReportSummaryResult({
    required this.psRevenuePiasters,
    required this.loungeRevenuePiasters,
    required this.creditCollectedPiasters,
    required this.expensesPiasters,
    required this.salariesPiasters,
    required this.netProfitPiasters,
    required this.statementRows,
    required this.elapsedMs,
    this.cashNetPiasters = 0,
    this.instapayNetPiasters = 0,
    this.walletNetPiasters = 0,
    this.creditIssuedPiasters = 0,
    this.isStatementTruncated = false,
  });

  final int psRevenuePiasters;
  final int loungeRevenuePiasters;
  final int creditCollectedPiasters;
  final int expensesPiasters;
  final int salariesPiasters;
  final int netProfitPiasters;
  final int cashNetPiasters;
  final int instapayNetPiasters;
  final int walletNetPiasters;
  final int creditIssuedPiasters;
  final List<ReportStatementRowVm> statementRows;
  final int elapsedMs;
  final bool isStatementTruncated;

  int get totalLiquidNetPiasters =>
      cashNetPiasters + instapayNetPiasters + walletNetPiasters;
}

ReportPdfDocument buildReportPdfDocument({
  required String businessName,
  required ReportSummaryResult result,
}) => ReportPdfDocument(
  businessName: businessName,
  title: 'كشف الحساب والتقارير المالية',
  subtitle: 'عدد الحركات: ${result.statementRows.length}',
  issuedAtLocal: DateTime.now(),
  kpiPairs: <({String label, String value})>[
    (label: 'أرباح الأجهزة', value: Money.fromPiasters(result.psRevenuePiasters).formatEgp()),
    (label: 'أرباح الصالة', value: Money.fromPiasters(result.loungeRevenuePiasters).formatEgp()),
    (label: 'مديونية محصلة', value: Money.fromPiasters(result.creditCollectedPiasters).formatEgp()),
    (label: 'المصاريف', value: Money.fromPiasters(result.expensesPiasters).formatEgp()),
    (label: 'رواتب ومسحوبات', value: Money.fromPiasters(result.salariesPiasters).formatEgp()),
    (label: 'صافي الربح', value: Money.fromPiasters(result.netProfitPiasters).formatEgp()),
    (label: 'نقدي (الدرج)', value: Money.fromPiasters(result.cashNetPiasters).formatEgp()),
    (label: 'إنستاباي', value: Money.fromPiasters(result.instapayNetPiasters).formatEgp()),
    (label: 'محفظة كاش', value: Money.fromPiasters(result.walletNetPiasters).formatEgp()),
    (label: 'إجمالي المحصّل', value: Money.fromPiasters(result.totalLiquidNetPiasters).formatEgp()),
  ],
  headers: const <String>['التاريخ', 'القسم', 'البيان', 'المسؤول', 'الفرع', 'المبلغ', 'التراكمي'],
  columnFlex: const <int>[2, 1, 3, 2, 1, 2, 2],
  rows: result.statementRows
      .map(
        (ReportStatementRowVm r) => ReportPdfTableRow(
          cells: <String>[
            ReportPdfBuilder.formatStamp(r.occurredAtUtc.toLocal()),
            r.sectionLabel,
            r.description,
            r.actorName,
            r.branchName,
            Money.fromPiasters(r.signedAmountPiasters).formatEgp(),
            Money.fromPiasters(r.runningBalancePiasters).formatEgp(),
          ],
        ),
      )
      .toList(growable: false),
);

ExcelTablePayload buildReportExcelPayload({
  required String businessName,
  required ReportSummaryResult result,
}) => ExcelTablePayload(
  sheetName: 'التقرير المالي',
  title: '$businessName — كشف الحساب والتقارير',
  subtitle: 'تاريخ الإصدار: ${ReportPdfBuilder.formatStamp(DateTime.now())}',
  summaryPairs: <List<String>>[
    <String>['أرباح الأجهزة', ReportExcelBuilder.formatPiastersText(result.psRevenuePiasters)],
    <String>['أرباح الصالة', ReportExcelBuilder.formatPiastersText(result.loungeRevenuePiasters)],
    <String>['مديونية محصلة', ReportExcelBuilder.formatPiastersText(result.creditCollectedPiasters)],
    <String>['إجمالي المصاريف', ReportExcelBuilder.formatPiastersText(result.expensesPiasters)],
    <String>['رواتب ومسحوبات', ReportExcelBuilder.formatPiastersText(result.salariesPiasters)],
    <String>['صافي الربح', ReportExcelBuilder.formatPiastersText(result.netProfitPiasters)],
    <String>['نقدي (الدرج)', ReportExcelBuilder.formatPiastersText(result.cashNetPiasters)],
    <String>['إنستاباي', ReportExcelBuilder.formatPiastersText(result.instapayNetPiasters)],
    <String>['محفظة كاش', ReportExcelBuilder.formatPiastersText(result.walletNetPiasters)],
    <String>['آجل مسجّل', ReportExcelBuilder.formatPiastersText(result.creditIssuedPiasters)],
    <String>['إجمالي المحصّل (كل الطرق)', ReportExcelBuilder.formatPiastersText(result.totalLiquidNetPiasters)],
  ],
  headers: const <String>['التاريخ', 'القسم', 'البيان', 'المسؤول', 'الفرع', 'المبلغ (ج.م)', 'الرصيد التراكمي (ج.م)'],
  rows: result.statementRows
      .map(
        (ReportStatementRowVm r) => <Object?>[
          ReportPdfBuilder.formatStamp(r.occurredAtUtc.toLocal()),
          r.sectionLabel,
          r.description,
          r.actorName,
          r.branchName,
          ReportExcelBuilder.piastersToCellDouble(r.signedAmountPiasters),
          ReportExcelBuilder.piastersToCellDouble(r.runningBalancePiasters),
        ],
      )
      .toList(growable: false),
);
