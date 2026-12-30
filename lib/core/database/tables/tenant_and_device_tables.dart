import 'package:drift/drift.dart';

/// Multi-tenant tree root matching `public.tenants`.
@DataClassName('TenantRow')
class Tenants extends Table {
  TextColumn get id => text()();
  TextColumn get businessName => text().withDefault(const Constant('Classico Pro'))();
  TextColumn get masterDeviceSerial => text().unique()();
  TextColumn get logoObjectKey => text().nullable()();
  TextColumn get logoContentHash => text().nullable()();
  TextColumn get licenseStatus => text().customConstraint(
    "NOT NULL DEFAULT 'active' CHECK (license_status IN ('active', 'suspended', 'revoked'))",
  )();
  IntColumn get maxDevices => integer().customConstraint(
    'NOT NULL DEFAULT 10 CHECK (max_devices >= 1 AND max_devices <= 50)',
  )();
  BoolColumn get multiBranchEnabled => boolean().withDefault(const Constant(false))();
  TextColumn get pageVisibilityJson => text().withDefault(const Constant('{}'))();
  TextColumn get settingsJson => text().withDefault(const Constant('{}'))();
  TextColumn get legacyMachineId => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Branches inside a tenant tree matching `public.branches`.
@DataClassName('BranchRow')
@TableIndex(name: 'idx_branches_tenant_updated', columns: {#tenantId, #updatedAt})
class Branches extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  TextColumn get code => text().withDefault(const Constant('MAIN'))();
  TextColumn get address => text().nullable()();
  TextColumn get phone => text().nullable()();
  BoolColumn get isMain => boolean().withDefault(const Constant(false))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Registered devices inside a tenant tree matching `public.tenant_devices`.
@DataClassName('TenantDeviceRow')
@TableIndex(name: 'idx_tenant_devices_tenant_updated', columns: {#tenantId, #updatedAt})
class TenantDevices extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get branchId => text().nullable().references(Branches, #id, onDelete: KeyAction.setNull)();
  TextColumn get deviceSerial => text()();
  TextColumn get boundPublicKey => text().nullable()();
  TextColumn get deviceLabel => text().withDefault(const Constant(''))();
  TextColumn get platform => text().customConstraint(
    "NOT NULL DEFAULT 'windows' CHECK (platform IN ('windows', 'android', 'macos', 'linux'))",
  )();
  TextColumn get role => text().customConstraint(
    "NOT NULL DEFAULT 'cashier' CHECK (role IN ('owner', 'admin', 'manager', 'cashier', 'waiter', 'viewer'))",
  )();
  BoolColumn get isMaster => boolean().withDefault(const Constant(false))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  TextColumn get permissionsJson => text().withDefault(const Constant('{}'))();
  DateTimeColumn get lastSeenAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => <Set<Column<Object>>>[
    <Column<Object>>{tenantId, deviceSerial},
  ];
}

/// Staff users matching `public.users`. Passwords/PINs stored hashed only.
@DataClassName('UserRow')
@TableIndex(name: 'idx_users_tenant_updated', columns: {#tenantId, #updatedAt})
class Users extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get branchId => text().nullable().references(Branches, #id, onDelete: KeyAction.setNull)();
  TextColumn get username => text()();
  TextColumn get displayName => text().withDefault(const Constant(''))();
  TextColumn get passwordHash => text()();
  TextColumn get pinHash => text().nullable()();
  TextColumn get role => text().customConstraint(
    "NOT NULL DEFAULT 'cashier' CHECK (role IN ('admin', 'manager', 'cashier', 'waiter'))",
  )();
  IntColumn get baseSalaryPiasters => integer().customConstraint(
    'NOT NULL DEFAULT 0 CHECK (base_salary_piasters >= 0)',
  )();
  TextColumn get salaryCycle => text().customConstraint(
    "NOT NULL DEFAULT 'monthly' CHECK (salary_cycle IN ('monthly', 'weekly'))",
  )();
  TextColumn get permissionsJson => text().withDefault(const Constant('{}'))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  BoolColumn get isProtectedAdmin => boolean().withDefault(const Constant(false))();
  DateTimeColumn get joinedAt => dateTime().withDefault(currentDateAndTime)();
  TextColumn get legacyId => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => <Set<Column<Object>>>[
    <Column<Object>>{tenantId, username},
  ];
}

/// Dynamic device pricing types matching `public.device_pricing_types`.
@DataClassName('DevicePricingTypeRow')
@TableIndex(name: 'idx_pricing_types_tenant_updated', columns: {#tenantId, #updatedAt})
class DevicePricingTypes extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  IntColumn get hourlyRatePiasters => integer().customConstraint(
    'NOT NULL DEFAULT 0 CHECK (hourly_rate_piasters >= 0)',
  )();
  TextColumn get category => text().customConstraint(
    "NOT NULL DEFAULT 'playstation' CHECK (category IN ('playstation', 'table', 'other'))",
  )();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Physical rooms/devices/tables matching `public.gaming_devices`.
@DataClassName('GamingDeviceRow')
@TableIndex(name: 'idx_gaming_devices_tenant_updated', columns: {#tenantId, #updatedAt})
class GamingDevices extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get branchId => text().nullable().references(Branches, #id, onDelete: KeyAction.setNull)();
  TextColumn get name => text()();
  TextColumn get category => text().customConstraint(
    "NOT NULL DEFAULT 'playstation' CHECK (category IN ('playstation', 'billiard', 'ping_pong', 'other'))",
  )();
  TextColumn get pricingTypeId =>
      text().nullable().references(DevicePricingTypes, #id, onDelete: KeyAction.setNull)();
  IntColumn get hourlyRatePiasters => integer().customConstraint(
    'NOT NULL DEFAULT 0 CHECK (hourly_rate_piasters >= 0)',
  )();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  TextColumn get legacyId => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Unified credit customers table matching `public.customers`.
/// Replaces legacy split `clientsDir` + `customers`.
@DataClassName('CustomerRow')
@TableIndex(name: 'idx_customers_tenant_updated', columns: {#tenantId, #updatedAt})
class Customers extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  TextColumn get phone => text().nullable()();
  IntColumn get creditLimitPiasters => integer().customConstraint(
    'NOT NULL DEFAULT 0 CHECK (credit_limit_piasters >= 0)',
  )();
  IntColumn get balancePiasters => integer().withDefault(const Constant(0))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  TextColumn get notes => text().nullable()();
  TextColumn get legacyId => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Gaming room sessions matching `public.sessions`. Money in integer piasters.
@DataClassName('SessionRow')
@TableIndex(name: 'idx_sessions_tenant_updated', columns: {#tenantId, #updatedAt})
@TableIndex.sql('''
  CREATE INDEX idx_sessions_keyset
    ON sessions (tenant_id, created_at DESC, id DESC);
''')
@TableIndex.sql('''
  CREATE INDEX idx_sessions_active
    ON sessions (tenant_id, status) WHERE status = 'running';
''')
@TableIndex.sql('''
  CREATE UNIQUE INDEX uq_sessions_one_running_per_device
    ON sessions (tenant_id, gaming_device_id)
    WHERE status = 'running' AND deleted_at IS NULL;
''')
class Sessions extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get branchId => text().nullable().references(Branches, #id, onDelete: KeyAction.setNull)();
  TextColumn get gamingDeviceId =>
      text().references(GamingDevices, #id, onDelete: KeyAction.restrict)();
  TextColumn get gamingDeviceName => text()();
  TextColumn get pricingTypeId =>
      text().nullable().references(DevicePricingTypes, #id, onDelete: KeyAction.setNull)();
  TextColumn get pricingTypeName => text().withDefault(const Constant(''))();
  TextColumn get status => text().customConstraint(
    "NOT NULL DEFAULT 'running' CHECK (status IN ('running', 'closed', 'transferred', 'voided'))",
  )();
  DateTimeColumn get startTimeUtc => dateTime()();
  DateTimeColumn get endTimeUtc => dateTime().nullable()();
  IntColumn get usedSeconds => integer().customConstraint(
    'NOT NULL DEFAULT 0 CHECK (used_seconds >= 0)',
  )();
  IntColumn get hourlyRatePiasters => integer().customConstraint(
    'NOT NULL CHECK (hourly_rate_piasters >= 0)',
  )();
  IntColumn get prepaidSeconds => integer().customConstraint(
    'NOT NULL DEFAULT 0 CHECK (prepaid_seconds >= 0)',
  )();
  IntColumn get timeCostPiasters => integer().customConstraint(
    'NOT NULL DEFAULT 0 CHECK (time_cost_piasters >= 0)',
  )();
  IntColumn get ordersTotalPiasters => integer().customConstraint(
    'NOT NULL DEFAULT 0 CHECK (orders_total_piasters >= 0)',
  )();
  IntColumn get totalPiasters => integer().customConstraint(
    'NOT NULL DEFAULT 0 CHECK (total_piasters >= 0)',
  )();
  TextColumn get paymentStatus => text().customConstraint(
    "NOT NULL DEFAULT 'open' CHECK (payment_status IN ('open', 'cash', 'instapay', 'wallet', 'split', 'credit', 'transferred', 'voided'))",
  )();
  TextColumn get customerId =>
      text().nullable().references(Customers, #id, onDelete: KeyAction.restrict)();
  TextColumn get processedByUserId =>
      text().nullable().references(Users, #id, onDelete: KeyAction.restrict)();
  TextColumn get originSessionId => text().nullable()();
  TextColumn get destinationRef => text().nullable()();
  TextColumn get notes => text().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  TextColumn get legacyId => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  List<String> get customConstraints => const <String>[
    "CHECK (status NOT IN ('closed', 'transferred', 'voided') OR processed_by_user_id IS NOT NULL)",
  ];

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}
