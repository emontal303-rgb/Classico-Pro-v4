import 'package:classico_pro/core/database/tables/tenant_and_device_tables.dart';
import 'package:drift/drift.dart';

/// Tournaments matching `public.tournaments`. Uses safe `public_slug`.
@DataClassName('TournamentRow')
@TableIndex(name: 'idx_tournaments_tenant_updated', columns: {#tenantId, #updatedAt})
class Tournaments extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get branchId => text().nullable().references(Branches, #id, onDelete: KeyAction.setNull)();
  TextColumn get publicSlug => text().unique()();
  TextColumn get title => text()();
  TextColumn get mode => text().customConstraint(
    "NOT NULL CHECK (mode IN ('cup', 'league', 'groups_knockout'))",
  )();
  TextColumn get status => text().customConstraint(
    "NOT NULL DEFAULT 'registration' CHECK (status IN ('registration', 'running', 'knockout', 'completed', 'archived'))",
  )();
  IntColumn get entryFeePiasters => integer().customConstraint(
    'NOT NULL DEFAULT 0 CHECK (entry_fee_piasters >= 0)',
  )();
  IntColumn get maxPlayers => integer().customConstraint(
    'NOT NULL CHECK (max_players >= 2 AND max_players <= 64)',
  )();
  IntColumn get groupsCount => integer().nullable()();
  IntColumn get playersPerGroup => integer().nullable()();
  IntColumn get qualifiersCount => integer().nullable()();
  TextColumn get prizesJson => text().withDefault(const Constant('[]'))();
  TextColumn get paymentMethodsJson => text().withDefault(const Constant('{}'))();
  BoolColumn get isRegistrationOpen => boolean().withDefault(const Constant(true))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  DateTimeColumn get completedAt => dateTime().nullable()();
  TextColumn get legacyId => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  List<String> get customConstraints => const <String>[
    'CHECK (groups_count IS NULL OR groups_count IN (2, 4, 8))',
    'CHECK (players_per_group IS NULL OR (players_per_group >= 3 AND players_per_group <= 6))',
    'CHECK (qualifiers_count IS NULL OR qualifiers_count IN (2, 4, 8, 16, 32))',
  ];

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Tournament players matching `public.tournament_players`.
@DataClassName('TournamentPlayerRow')
@TableIndex.sql('''
  CREATE INDEX idx_tournament_players_tourn
    ON tournament_players (tournament_id) WHERE deleted_at IS NULL;
''')
@TableIndex.sql('''
  CREATE UNIQUE INDEX uq_tournament_active_nickname
    ON tournament_players (tournament_id, LOWER(TRIM(nickname)))
    WHERE deleted_at IS NULL AND approval_status <> 'rejected';
''')
class TournamentPlayers extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get tournamentId => text().references(Tournaments, #id, onDelete: KeyAction.cascade)();
  TextColumn get fullName => text()();
  TextColumn get nickname => text()();
  TextColumn get phone => text().nullable()();
  IntColumn get logoId => integer().customConstraint(
    'NOT NULL DEFAULT 0 CHECK (logo_id >= 0 AND logo_id <= 63)',
  )();
  TextColumn get approvalStatus => text().customConstraint(
    "NOT NULL DEFAULT 'pending' CHECK (approval_status IN ('pending', 'approved', 'rejected'))",
  )();
  TextColumn get paymentStatus => text().customConstraint(
    "NOT NULL DEFAULT 'pending' CHECK (payment_status IN ('free', 'pending', 'partial', 'full'))",
  )();
  IntColumn get paidPiasters => integer().customConstraint(
    'NOT NULL DEFAULT 0 CHECK (paid_piasters >= 0)',
  )();
  TextColumn get senderNumber => text().nullable()();
  TextColumn get transactionRef => text().nullable()();
  TextColumn get playerTokenHash => text().nullable()();
  IntColumn get groupIndex => integer().nullable()();
  IntColumn get seedOrder => integer().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Tournament matches matching `public.tournament_matches`.
@DataClassName('TournamentMatchRow')
@TableIndex.sql('''
  CREATE INDEX idx_tournament_matches_tourn
    ON tournament_matches (tournament_id) WHERE deleted_at IS NULL;
''')
class TournamentMatches extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get tournamentId => text().references(Tournaments, #id, onDelete: KeyAction.cascade)();
  TextColumn get stage => text().customConstraint(
    "NOT NULL CHECK (stage IN ('group', 'knockout', 'league'))",
  )();
  IntColumn get groupIndex => integer().nullable()();
  IntColumn get roundNumber => integer().withDefault(const Constant(1))();
  IntColumn get matchOrder => integer().withDefault(const Constant(1))();
  @ReferenceName('matchesAsPlayerA')
  TextColumn get playerAId =>
      text().nullable().references(TournamentPlayers, #id, onDelete: KeyAction.setNull)();
  @ReferenceName('matchesAsPlayerB')
  TextColumn get playerBId =>
      text().nullable().references(TournamentPlayers, #id, onDelete: KeyAction.setNull)();
  IntColumn get scoreA => integer().nullable()();
  IntColumn get scoreB => integer().nullable()();
  IntColumn get penaltiesA => integer().nullable()();
  IntColumn get penaltiesB => integer().nullable()();
  @ReferenceName('matchesWon')
  TextColumn get winnerId =>
      text().nullable().references(TournamentPlayers, #id, onDelete: KeyAction.setNull)();
  BoolColumn get isBye => boolean().withDefault(const Constant(false))();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  TextColumn get refereeName => text().withDefault(const Constant(''))();
  TextColumn get nextMatchId => text().nullable()();
  TextColumn get nextMatchSlot => text().nullable()();
  DateTimeColumn get playedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  List<String> get customConstraints => const <String>[
    "CHECK (next_match_slot IS NULL OR next_match_slot IN ('a', 'b'))",
  ];

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Tournament payments matching `public.tournament_payments`.
@DataClassName('TournamentPaymentRow')
@TableIndex.sql('''
  CREATE INDEX idx_tournament_payments_tourn
    ON tournament_payments (tournament_id, occurred_at DESC);
''')
class TournamentPayments extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get tournamentId => text().references(Tournaments, #id, onDelete: KeyAction.cascade)();
  TextColumn get playerId =>
      text().references(TournamentPlayers, #id, onDelete: KeyAction.restrict)();
  IntColumn get amountPiasters => integer().customConstraint(
    'NOT NULL CHECK (amount_piasters <> 0)',
  )();
  TextColumn get method => text().customConstraint(
    "NOT NULL DEFAULT 'cash' CHECK (method IN ('cash', 'instapay', 'wallet', 'refund'))",
  )();
  BoolColumn get isArchivedSweep => boolean().withDefault(const Constant(false))();
  TextColumn get processedByUserId =>
      text().nullable().references(Users, #id, onDelete: KeyAction.restrict)();
  TextColumn get notes => text().withDefault(const Constant(''))();
  DateTimeColumn get occurredAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Remote license controls mirror matching `public.license_controls`.
@DataClassName('LicenseControlRow')
class LicenseControls extends Table {
  TextColumn get deviceSerial => text()();
  TextColumn get tenantId => text().nullable().references(Tenants, #id, onDelete: KeyAction.setNull)();
  TextColumn get businessName => text().withDefault(const Constant(''))();
  TextColumn get status => text().customConstraint(
    "NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'suspended', 'revoked'))",
  )();
  DateTimeColumn get baseExpiresAt => dateTime().nullable()();
  DateTimeColumn get overrideExpiresAt => dateTime().nullable()();
  IntColumn get adjustDays => integer().withDefault(const Constant(0))();
  IntColumn get maxDevices => integer().customConstraint(
    'NOT NULL DEFAULT 10 CHECK (max_devices >= 1 AND max_devices <= 50)',
  )();
  TextColumn get reason => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{deviceSerial};
}

/// Linked subordinate grants matching `public.linked_device_grants`.
@DataClassName('LinkedDeviceGrantRow')
@TableIndex(name: 'idx_linked_grants_tenant', columns: {#tenantId, #isActive})
class LinkedDeviceGrants extends Table {
  TextColumn get employeeSerial => text()();
  TextColumn get masterSerial => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get branchId => text().nullable().references(Branches, #id, onDelete: KeyAction.setNull)();
  TextColumn get boundPublicKey => text().nullable()();
  TextColumn get employeeName => text().withDefault(const Constant(''))();
  TextColumn get platform => text().customConstraint(
    "NOT NULL DEFAULT 'android' CHECK (platform IN ('windows', 'android', 'macos', 'linux'))",
  )();
  TextColumn get role => text().customConstraint(
    "NOT NULL DEFAULT 'cashier' CHECK (role IN ('admin', 'manager', 'cashier', 'waiter', 'viewer'))",
  )();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  TextColumn get permissionsJson => text().withDefault(const Constant('{}'))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{employeeSerial};
}

/// Consent-based device link requests matching `public.device_link_requests`.
@DataClassName('DeviceLinkRequestRow')
@TableIndex(name: 'idx_link_requests_tenant', columns: {#tenantId, #status})
@TableIndex.sql('''
  CREATE INDEX idx_link_requests_target
    ON device_link_requests (target_serial, status)
    WHERE status = 'pending';
''')
class DeviceLinkRequests extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get branchId => text().nullable().references(Branches, #id, onDelete: KeyAction.setNull)();
  TextColumn get masterSerial => text()();
  TextColumn get businessName => text().withDefault(const Constant(''))();
  TextColumn get targetSerial => text()();
  TextColumn get targetPublicKey => text().nullable()();
  TextColumn get employeeName => text().withDefault(const Constant(''))();
  TextColumn get platform => text().customConstraint(
    "NOT NULL DEFAULT 'android' CHECK (platform IN ('windows', 'android', 'macos', 'linux'))",
  )();
  TextColumn get role => text().customConstraint(
    "NOT NULL DEFAULT 'cashier' CHECK (role IN ('admin', 'manager', 'cashier', 'waiter', 'viewer'))",
  )();
  TextColumn get permissionsJson => text().withDefault(const Constant('{}'))();
  TextColumn get status => text().customConstraint(
    "NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected', 'cancelled'))",
  )();
  DateTimeColumn get expiresAt => dateTime()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  List<String> get customConstraints => const <String>[
    'CHECK (master_serial <> target_serial)',
  ];

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Idempotency ledger matching `public.processed_mutations`.
@DataClassName('ProcessedMutationRow')
class ProcessedMutations extends Table {
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get mutationId => text()();
  TextColumn get entityType => text()();
  TextColumn get resultJson => text().withDefault(const Constant('{}'))();
  DateTimeColumn get processedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{tenantId, mutationId};
}

/// Immutable audit log matching `public.audit_logs`.
@DataClassName('AuditLogRow')
@TableIndex.sql('''
  CREATE INDEX idx_audit_logs_keyset
    ON audit_logs (tenant_id, created_at DESC, id DESC);
''')
class AuditLogs extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get branchId => text().nullable().references(Branches, #id, onDelete: KeyAction.setNull)();
  TextColumn get deviceId =>
      text().nullable().references(TenantDevices, #id, onDelete: KeyAction.setNull)();
  TextColumn get actorUserId =>
      text().nullable().references(Users, #id, onDelete: KeyAction.setNull)();
  TextColumn get action => text()();
  TextColumn get severity => text().customConstraint(
    "NOT NULL DEFAULT 'info' CHECK (severity IN ('info', 'warning', 'critical'))",
  )();
  TextColumn get entityType => text()();
  TextColumn get entityId => text().nullable()();
  TextColumn get summary => text().withDefault(const Constant(''))();
  TextColumn get beforeJson => text().nullable()();
  TextColumn get afterJson => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}
