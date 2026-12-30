import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/tables/inventory_and_lounge_tables.dart';
import 'package:classico_pro/core/database/tables/tenant_and_device_tables.dart';
import 'package:drift/drift.dart';

part 'operations_dao.g.dart';

/// Tenant-scoped data access for pricing types, gaming devices, sessions,
/// session orders, lounge invoices, lounge invoice items, and customers.
@DriftAccessor(
  tables: <Type>[
    DevicePricingTypes,
    GamingDevices,
    Sessions,
    SessionOrders,
    LoungeInvoices,
    LoungeInvoiceItems,
    Customers,
  ],
)
class OperationsDao extends DatabaseAccessor<AppDatabase>
    with _$OperationsDaoMixin {
  OperationsDao(super.attachedDatabase);

  Future<List<DevicePricingTypeRow>> listPricingTypes(String tenantId) {
    return (select(devicePricingTypes)
          ..where(
            ($DevicePricingTypesTable t) =>
                t.tenantId.equals(tenantId) &
                t.deletedAt.isNull() &
                t.isActive.equals(true),
          )
          ..orderBy(<OrderClauseGenerator<$DevicePricingTypesTable>>[
            ($DevicePricingTypesTable t) => OrderingTerm.asc(t.sortOrder),
            ($DevicePricingTypesTable t) => OrderingTerm.asc(t.name),
          ]))
        .get();
  }

  Future<void> insertPricingType(DevicePricingTypesCompanion row) =>
      into(devicePricingTypes).insert(row);

  Future<DevicePricingTypeRow?> getPricingType(String tenantId, String id) {
    return (select(devicePricingTypes)
          ..where(
            ($DevicePricingTypesTable t) =>
                t.tenantId.equals(tenantId) & t.id.equals(id),
          ))
        .getSingleOrNull();
  }

  Future<void> insertGamingDevice(GamingDevicesCompanion row) =>
      into(gamingDevices).insert(row);

  Future<GamingDeviceRow?> getGamingDevice(String tenantId, String id) {
    return (select(gamingDevices)
          ..where(
            ($GamingDevicesTable t) =>
                t.tenantId.equals(tenantId) & t.id.equals(id),
          ))
        .getSingleOrNull();
  }

  Future<void> insertSession(SessionsCompanion row) =>
      into(sessions).insert(row);

  Future<SessionRow?> getSession(String tenantId, String id) {
    return (select(sessions)
          ..where(
            ($SessionsTable t) => t.tenantId.equals(tenantId) & t.id.equals(id),
          ))
        .getSingleOrNull();
  }

  Future<SessionRow?> findRunningSessionOnDevice(
    String tenantId,
    String deviceId,
  ) {
    return (select(sessions)
          ..where(
            ($SessionsTable t) =>
                t.tenantId.equals(tenantId) &
                t.gamingDeviceId.equals(deviceId) &
                t.status.equals('running') &
                t.deletedAt.isNull(),
          ))
        .getSingleOrNull();
  }

  Future<void> updateSession(
    String tenantId,
    String id,
    SessionsCompanion patch,
  ) {
    return (update(sessions)
          ..where(
            ($SessionsTable t) => t.tenantId.equals(tenantId) & t.id.equals(id),
          ))
        .write(patch);
  }

  Future<void> insertSessionOrder(SessionOrdersCompanion row) =>
      into(sessionOrders).insert(row);

  Future<List<SessionOrderRow>> listSessionOrders(
    String tenantId,
    String sessionId,
  ) {
    return (select(sessionOrders)
          ..where(
            ($SessionOrdersTable t) =>
                t.tenantId.equals(tenantId) &
                t.sessionId.equals(sessionId) &
                t.deletedAt.isNull(),
          )
          ..orderBy(<OrderClauseGenerator<$SessionOrdersTable>>[
            ($SessionOrdersTable t) => OrderingTerm.asc(t.createdAt),
          ]))
        .get();
  }

  Future<void> softDeleteSessionOrder(
    String tenantId,
    String orderId,
    DateTime nowUtc,
  ) {
    return (update(sessionOrders)
          ..where(
            ($SessionOrdersTable t) =>
                t.tenantId.equals(tenantId) & t.id.equals(orderId),
          ))
        .write(
      SessionOrdersCompanion(
        deletedAt: Value<DateTime>(nowUtc.toUtc()),
        updatedAt: Value<DateTime>(nowUtc.toUtc()),
      ),
    );
  }

  Future<void> insertLoungeInvoice(LoungeInvoicesCompanion row) =>
      into(loungeInvoices).insert(row);

  Future<LoungeInvoiceRow?> getLoungeInvoice(String tenantId, String id) {
    return (select(loungeInvoices)
          ..where(
            ($LoungeInvoicesTable t) =>
                t.tenantId.equals(tenantId) & t.id.equals(id),
          ))
        .getSingleOrNull();
  }

  Future<void> updateLoungeInvoice(
    String tenantId,
    String id,
    LoungeInvoicesCompanion patch,
  ) {
    return (update(loungeInvoices)
          ..where(
            ($LoungeInvoicesTable t) =>
                t.tenantId.equals(tenantId) & t.id.equals(id),
          ))
        .write(patch);
  }

  Future<void> insertLoungeInvoiceItem(LoungeInvoiceItemsCompanion row) =>
      into(loungeInvoiceItems).insert(row);

  Future<List<LoungeInvoiceItemRow>> listLoungeInvoiceItems(
    String tenantId,
    String invoiceId,
  ) {
    return (select(loungeInvoiceItems)
          ..where(
            ($LoungeInvoiceItemsTable t) =>
                t.tenantId.equals(tenantId) &
                t.loungeInvoiceId.equals(invoiceId) &
                t.deletedAt.isNull(),
          )
          ..orderBy(<OrderClauseGenerator<$LoungeInvoiceItemsTable>>[
            ($LoungeInvoiceItemsTable t) => OrderingTerm.asc(t.createdAt),
          ]))
        .get();
  }

  Future<void> softDeleteLoungeInvoiceItem(
    String tenantId,
    String itemId,
    DateTime nowUtc,
  ) {
    return (update(loungeInvoiceItems)
          ..where(
            ($LoungeInvoiceItemsTable t) =>
                t.tenantId.equals(tenantId) & t.id.equals(itemId),
          ))
        .write(
      LoungeInvoiceItemsCompanion(
        deletedAt: Value<DateTime>(nowUtc.toUtc()),
        updatedAt: Value<DateTime>(nowUtc.toUtc()),
      ),
    );
  }

  Future<void> insertCustomer(CustomersCompanion row) =>
      into(customers).insert(row);

  Future<CustomerRow?> getCustomer(String tenantId, String id) {
    return (select(customers)
          ..where(
            ($CustomersTable t) =>
                t.tenantId.equals(tenantId) & t.id.equals(id),
          ))
        .getSingleOrNull();
  }

  Future<void> updateCustomer(
    String tenantId,
    String id,
    CustomersCompanion patch,
  ) {
    return (update(customers)
          ..where(
            ($CustomersTable t) =>
                t.tenantId.equals(tenantId) & t.id.equals(id),
          ))
        .write(patch);
  }

  Future<int> recomputeSessionOrdersTotal(
    String tenantId,
    String sessionId,
  ) async {
    final List<SessionOrderRow> orders = await listSessionOrders(
      tenantId,
      sessionId,
    );
    int total = 0;
    for (final SessionOrderRow o in orders) {
      total += o.totalPiasters;
    }
    return total;
  }

  Future<int> recomputeLoungeInvoiceTotal(
    String tenantId,
    String invoiceId,
  ) async {
    final List<LoungeInvoiceItemRow> items = await listLoungeInvoiceItems(
      tenantId,
      invoiceId,
    );
    int total = 0;
    for (final LoungeInvoiceItemRow item in items) {
      total += item.totalPiasters;
    }
    return total;
  }
}
