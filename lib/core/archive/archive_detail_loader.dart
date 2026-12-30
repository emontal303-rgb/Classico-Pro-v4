import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/archive/archive_models.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:drift/drift.dart';

/// Loads full line-item details for any archived session, lounge invoice, or
/// customer ledger entry (supporting View Detail Modal & B&W thermal reprint).
class ArchiveDetailLoader {
  const ArchiveDetailLoader(this.db);

  final AppDatabase db;

  Future<ArchiveDetailVm> loadDetail(String tenantId, ArchiveItemVm item) async {
    if (item.tab == ArchiveTab.devices) {
      final SessionRow? s = await db.operationsDao.getSession(tenantId, item.id);
      if (s == null) return _fallback(item);
      final List<SessionOrderRow> orders = await (db.select(
        db.sessionOrders,
      )..where(
            ($SessionOrdersTable t) =>
                t.tenantId.equals(tenantId) &
                t.sessionId.equals(s.id) &
                t.deletedAt.isNull(),
          ))
          .get();
      return ArchiveDetailVm(
        item: item,
        metaPairs: <({String label, String value})>[
          (label: 'الجهاز', value: s.gamingDeviceName),
          (label: 'الفئة', value: s.pricingTypeName.isEmpty ? '—' : s.pricingTypeName),
          (label: 'المدة', value: _formatDuration(s.usedSeconds)),
          (label: 'سعر الساعة', value: Money.fromPiasters(s.hourlyRatePiasters).formatEgp()),
          (label: 'الحالة', value: item.badgeLabel),
          (label: 'الفرع', value: item.branchName),
          (label: 'المسؤول', value: item.actorName),
        ],
        timeDetailLabel: 'قيمة الوقت (${_formatDuration(s.usedSeconds)})',
        timeCostPiasters: s.timeCostPiasters,
        lines: orders
            .map(
              (SessionOrderRow o) => ArchiveDetailLine(
                title: o.itemNameSnapshot,
                qtyLabel: '${o.qty}',
                amountPiasters: o.totalPiasters,
                unitPricePiasters: o.unitPricePiasters,
              ),
            )
            .toList(growable: false),
        totalPiasters: s.totalPiasters,
      );
    }

    if (item.tab == ArchiveTab.lounge) {
      final LoungeInvoiceRow? inv = await db.operationsDao.getLoungeInvoice(
        tenantId,
        item.id,
      );
      if (inv == null) return _fallback(item);
      final List<LoungeInvoiceItemRow> items = await (db.select(
        db.loungeInvoiceItems,
      )..where(
            ($LoungeInvoiceItemsTable t) =>
                t.tenantId.equals(tenantId) &
                t.loungeInvoiceId.equals(inv.id) &
                t.deletedAt.isNull(),
          ))
          .get();
      return ArchiveDetailVm(
        item: item,
        metaPairs: <({String label, String value})>[
          (label: 'الفاتورة', value: inv.tableLabel),
          (label: 'الحالة', value: item.badgeLabel),
          (label: 'الفرع', value: item.branchName),
          (label: 'المسؤول', value: item.actorName),
        ],
        lines: items
            .map(
              (LoungeInvoiceItemRow l) => ArchiveDetailLine(
                title: l.itemNameSnapshot,
                qtyLabel: '${l.qty}',
                amountPiasters: l.totalPiasters,
                unitPricePiasters: l.unitPricePiasters,
              ),
            )
            .toList(growable: false),
        totalPiasters: inv.totalPiasters,
      );
    }

    return _fallback(item);
  }

  ArchiveDetailVm _fallback(ArchiveItemVm item) {
    return ArchiveDetailVm(
      item: item,
      metaPairs: <({String label, String value})>[
        (label: 'البيان', value: item.title),
        (label: 'التفاصيل', value: item.subtitle),
        (label: 'الحالة', value: item.badgeLabel),
        (label: 'الفرع', value: item.branchName),
        (label: 'المسؤول', value: item.actorName),
      ],
      lines: const <ArchiveDetailLine>[],
      totalPiasters: item.amountPiasters,
    );
  }

  static String _formatDuration(int totalSeconds) {
    final int h = totalSeconds ~/ 3600;
    final int m = (totalSeconds % 3600) ~/ 60;
    final int s = totalSeconds % 60;
    return '${h.toString().padLeft(2, '0')}:'
        '${m.toString().padLeft(2, '0')}:'
        '${s.toString().padLeft(2, '0')}';
  }
}
