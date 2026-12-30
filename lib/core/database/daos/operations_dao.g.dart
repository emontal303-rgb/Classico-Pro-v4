// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'operations_dao.dart';

// ignore_for_file: type=lint
mixin _$OperationsDaoMixin on DatabaseAccessor<AppDatabase> {
  $TenantsTable get tenants => attachedDatabase.tenants;
  $DevicePricingTypesTable get devicePricingTypes =>
      attachedDatabase.devicePricingTypes;
  $BranchesTable get branches => attachedDatabase.branches;
  $GamingDevicesTable get gamingDevices => attachedDatabase.gamingDevices;
  $CustomersTable get customers => attachedDatabase.customers;
  $UsersTable get users => attachedDatabase.users;
  $SessionsTable get sessions => attachedDatabase.sessions;
  $RawIngredientsTable get rawIngredients => attachedDatabase.rawIngredients;
  $MenuItemsTable get menuItems => attachedDatabase.menuItems;
  $SessionOrdersTable get sessionOrders => attachedDatabase.sessionOrders;
  $LoungeInvoicesTable get loungeInvoices => attachedDatabase.loungeInvoices;
  $LoungeInvoiceItemsTable get loungeInvoiceItems =>
      attachedDatabase.loungeInvoiceItems;
  OperationsDaoManager get managers => OperationsDaoManager(this);
}

class OperationsDaoManager {
  final _$OperationsDaoMixin _db;
  OperationsDaoManager(this._db);
  $$TenantsTableTableManager get tenants =>
      $$TenantsTableTableManager(_db.attachedDatabase, _db.tenants);
  $$DevicePricingTypesTableTableManager get devicePricingTypes =>
      $$DevicePricingTypesTableTableManager(
        _db.attachedDatabase,
        _db.devicePricingTypes,
      );
  $$BranchesTableTableManager get branches =>
      $$BranchesTableTableManager(_db.attachedDatabase, _db.branches);
  $$GamingDevicesTableTableManager get gamingDevices =>
      $$GamingDevicesTableTableManager(_db.attachedDatabase, _db.gamingDevices);
  $$CustomersTableTableManager get customers =>
      $$CustomersTableTableManager(_db.attachedDatabase, _db.customers);
  $$UsersTableTableManager get users =>
      $$UsersTableTableManager(_db.attachedDatabase, _db.users);
  $$SessionsTableTableManager get sessions =>
      $$SessionsTableTableManager(_db.attachedDatabase, _db.sessions);
  $$RawIngredientsTableTableManager get rawIngredients =>
      $$RawIngredientsTableTableManager(
        _db.attachedDatabase,
        _db.rawIngredients,
      );
  $$MenuItemsTableTableManager get menuItems =>
      $$MenuItemsTableTableManager(_db.attachedDatabase, _db.menuItems);
  $$SessionOrdersTableTableManager get sessionOrders =>
      $$SessionOrdersTableTableManager(_db.attachedDatabase, _db.sessionOrders);
  $$LoungeInvoicesTableTableManager get loungeInvoices =>
      $$LoungeInvoicesTableTableManager(
        _db.attachedDatabase,
        _db.loungeInvoices,
      );
  $$LoungeInvoiceItemsTableTableManager get loungeInvoiceItems =>
      $$LoungeInvoiceItemsTableTableManager(
        _db.attachedDatabase,
        _db.loungeInvoiceItems,
      );
}
