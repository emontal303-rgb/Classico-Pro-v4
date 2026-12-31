class BiLabeledValue {
  const BiLabeledValue({
    required this.label,
    required this.primaryPiasters,
    this.secondaryPiasters = 0,
    this.count = 0,
  });

  final String label;
  final int primaryPiasters;
  final int secondaryPiasters;
  final int count;
}

class BiSingleItemDailyPoint {
  const BiSingleItemDailyPoint({
    required this.dateLabel,
    required this.psQty,
    required this.loungeQty,
    required this.psRevenuePiasters,
    required this.loungeRevenuePiasters,
  });

  final String dateLabel;
  final int psQty;
  final int loungeQty;
  final int psRevenuePiasters;
  final int loungeRevenuePiasters;
}

class BiSingleItemInquiry {
  const BiSingleItemInquiry({
    required this.itemName,
    required this.totalQty,
    required this.totalRevenuePiasters,
    required this.psQty,
    required this.loungeQty,
    required this.psRevenuePiasters,
    required this.loungeRevenuePiasters,
    required this.dailySeries,
  });

  final String itemName;
  final int totalQty;
  final int totalRevenuePiasters;
  final int psQty;
  final int loungeQty;
  final int psRevenuePiasters;
  final int loungeRevenuePiasters;
  final List<BiSingleItemDailyPoint> dailySeries;
}

class BiAnalyticsSnapshot {
  const BiAnalyticsSnapshot({
    required this.totalRevenuePiasters,
    required this.totalOutflowPiasters,
    required this.netProfitPiasters,
    required this.branchComparison,
    required this.peakHours,
    required this.topItems,
    required this.availableSoldItemNames,
    required this.psRevenuePiasters,
    required this.loungeRevenuePiasters,
    required this.staffPerformance,
    required this.incomeVsExpenses14d,
    required this.debtCollectedPiasters,
    required this.debtRemainingPiasters,
    required this.top5Debtors,
    required this.monthlyProfits12m,
    required this.elapsedMs,
    this.singleItemInquiry,
    this.deviceUsage = const <BiLabeledValue>[],
    this.weekdaySales = const <BiLabeledValue>[],
    this.psVsLounge14d = const <BiLabeledValue>[],
    this.itemMargins = const <BiLabeledValue>[],
  });

  final int totalRevenuePiasters;
  final int totalOutflowPiasters;
  final int netProfitPiasters;
  final List<BiLabeledValue> branchComparison;
  final List<BiLabeledValue> peakHours;
  final List<BiLabeledValue> topItems;
  final List<String> availableSoldItemNames;
  final BiSingleItemInquiry? singleItemInquiry;
  final int psRevenuePiasters;
  final int loungeRevenuePiasters;
  final List<BiLabeledValue> staffPerformance;
  final List<BiLabeledValue> incomeVsExpenses14d;
  final int debtCollectedPiasters;
  final int debtRemainingPiasters;
  final List<BiLabeledValue> top5Debtors;
  final List<BiLabeledValue> monthlyProfits12m;
  final int elapsedMs;
  final List<BiLabeledValue> deviceUsage;
  final List<BiLabeledValue> weekdaySales;
  final List<BiLabeledValue> psVsLounge14d;
  final List<BiLabeledValue> itemMargins;

  String? get peakHourLabel {
    BiLabeledValue? best;
    for (final BiLabeledValue h in peakHours) {
      if (h.primaryPiasters <= 0 && h.count <= 0) continue;
      if (best == null || h.primaryPiasters > best.primaryPiasters) best = h;
    }
    return best?.label;
  }

  String? get bestWeekdayLabel {
    BiLabeledValue? best;
    for (final BiLabeledValue d in weekdaySales) {
      if (d.primaryPiasters <= 0) continue;
      if (best == null || d.primaryPiasters > best.primaryPiasters) best = d;
    }
    return best?.label;
  }
}
