/// Specification for one cloud-mirrored syncable table.
///
/// Enforces explicit column lists (zero `select('*')`), causal ordering,
/// append-only protection, boolean column normalization, `NUMERIC(14,4)`
/// `ScaledQty` conversion, and safe soft-delete delta pulls.
class SyncTableSpec {
  const SyncTableSpec({
    required this.tableName,
    required this.causalOrder,
    required this.pullColumns,
    this.isAppendOnly = false,
    this.supportsSoftDelete = true,
    this.hasUpdatedAt = true,
    this.cursorTimestampColumn = 'updated_at',
    this.scaledQtyColumns = const <String>{},
    this.boolColumns = const <String>{},
    this.jsonColumns = const <String>{},
    this.timestampColumns = const <String>{},
    this.supportsFieldMerge = false,
    this.primaryKeyColumn = 'id',
  });

  final String tableName;
  final int causalOrder;
  final List<String> pullColumns;
  final bool isAppendOnly;
  final bool supportsSoftDelete;
  final bool hasUpdatedAt;
  final String cursorTimestampColumn;
  final Set<String> scaledQtyColumns;
  final Set<String> boolColumns;
  final Set<String> jsonColumns;
  final Set<String> timestampColumns;
  final bool supportsFieldMerge;
  final String primaryKeyColumn;

  String get selectParam => pullColumns.join(',');
}

/// Authoritative catalog of syncable tables matching `supabase/migrations/` 1:1.
/// Note: `users` explicitly omits `password_hash` and `pin_hash` on pull so
/// PostgREST column-level security (`0004`) is always satisfied!
abstract final class SyncTableCatalog {
  static const int maxBatchSize = 50;
  static const int deltaPageLimit = 200;
  static const int maxPagesPerTablePerCycle = 20;

  static const Set<String> appendOnlyTables = <String>{
    'journal_entries',
    'journal_lines',
    'stock_movements',
    'customer_ledger',
    'tournament_payments',
    'audit_logs',
  };

  static const List<SyncTableSpec> pullTables = <SyncTableSpec>[
    SyncTableSpec(
      tableName: 'branches',
      causalOrder: 20,
      pullColumns: <String>[
        'id', 'tenant_id', 'name', 'code', 'address', 'phone',
        'is_main', 'is_active', 'created_at', 'updated_at', 'deleted_at',
      ],
      boolColumns: <String>{'is_main', 'is_active'},
      timestampColumns: <String>{'created_at', 'updated_at', 'deleted_at'},
    ),
    SyncTableSpec(
      tableName: 'device_pricing_types',
      causalOrder: 30,
      pullColumns: <String>[
        'id', 'tenant_id', 'name', 'hourly_rate_piasters', 'category',
        'sort_order', 'is_active', 'created_at', 'updated_at', 'deleted_at',
      ],
      boolColumns: <String>{'is_active'},
      timestampColumns: <String>{'created_at', 'updated_at', 'deleted_at'},
    ),
    SyncTableSpec(
      tableName: 'users',
      causalOrder: 35,
      pullColumns: <String>[
        'id', 'tenant_id', 'branch_id', 'username', 'display_name', 'role',
        'base_salary_piasters', 'salary_cycle', 'permissions_json',
        'is_active', 'is_protected_admin', 'joined_at', 'legacy_id',
        'created_at', 'updated_at', 'deleted_at',
      ],
      boolColumns: <String>{'is_active', 'is_protected_admin'},
      jsonColumns: <String>{'permissions_json'},
      timestampColumns: <String>{'joined_at', 'created_at', 'updated_at', 'deleted_at'},
    ),
    SyncTableSpec(
      tableName: 'gaming_devices',
      causalOrder: 40,
      pullColumns: <String>[
        'id', 'tenant_id', 'branch_id', 'name', 'category', 'pricing_type_id',
        'hourly_rate_piasters', 'sort_order', 'is_active', 'legacy_id',
        'created_at', 'updated_at', 'deleted_at',
      ],
      boolColumns: <String>{'is_active'},
      timestampColumns: <String>{'created_at', 'updated_at', 'deleted_at'},
    ),
    SyncTableSpec(
      tableName: 'raw_ingredients',
      causalOrder: 40,
      pullColumns: <String>[
        'id', 'tenant_id', 'branch_id', 'name', 'base_unit',
        'current_qty', 'min_threshold', 'wac_cost_piasters_per_unit',
        'is_active', 'created_at', 'updated_at', 'deleted_at',
      ],
      scaledQtyColumns: <String>{
        'current_qty', 'min_threshold', 'wac_cost_piasters_per_unit',
      },
      boolColumns: <String>{'is_active'},
      timestampColumns: <String>{'created_at', 'updated_at', 'deleted_at'},
    ),
    SyncTableSpec(
      tableName: 'menu_items',
      causalOrder: 45,
      pullColumns: <String>[
        'id', 'tenant_id', 'name', 'category_key', 'sale_price_piasters',
        'is_direct_stock', 'direct_ingredient_id', 'is_active', 'legacy_id',
        'created_at', 'updated_at', 'deleted_at',
      ],
      boolColumns: <String>{'is_direct_stock', 'is_active'},
      timestampColumns: <String>{'created_at', 'updated_at', 'deleted_at'},
    ),
    SyncTableSpec(
      tableName: 'customers',
      causalOrder: 45,
      pullColumns: <String>[
        'id', 'tenant_id', 'name', 'phone', 'credit_limit_piasters',
        'balance_piasters', 'is_archived', 'notes', 'legacy_id',
        'created_at', 'updated_at', 'deleted_at',
      ],
      boolColumns: <String>{'is_archived'},
      timestampColumns: <String>{'created_at', 'updated_at', 'deleted_at'},
    ),
    SyncTableSpec(
      tableName: 'ledger_accounts',
      causalOrder: 45,
      pullColumns: <String>[
        'id', 'tenant_id', 'code', 'name', 'account_type', 'is_system',
        'created_at', 'updated_at', 'deleted_at',
      ],
      boolColumns: <String>{'is_system'},
      timestampColumns: <String>{'created_at', 'updated_at', 'deleted_at'},
    ),
    SyncTableSpec(
      tableName: 'recipes',
      causalOrder: 50,
      pullColumns: <String>[
        'id', 'tenant_id', 'menu_item_id', 'yield_qty', 'modifiers_json',
        'created_at', 'updated_at', 'deleted_at',
      ],
      scaledQtyColumns: <String>{'yield_qty'},
      jsonColumns: <String>{'modifiers_json'},
      timestampColumns: <String>{'created_at', 'updated_at', 'deleted_at'},
    ),
    SyncTableSpec(
      tableName: 'recipe_items',
      causalOrder: 55,
      pullColumns: <String>[
        'id', 'tenant_id', 'recipe_id', 'raw_ingredient_id', 'qty_base_units',
        'created_at', 'updated_at', 'deleted_at',
      ],
      scaledQtyColumns: <String>{'qty_base_units'},
      timestampColumns: <String>{'created_at', 'updated_at', 'deleted_at'},
    ),
    SyncTableSpec(
      tableName: 'sessions',
      causalOrder: 60,
      supportsFieldMerge: true,
      pullColumns: <String>[
        'id', 'tenant_id', 'branch_id', 'gaming_device_id', 'gaming_device_name',
        'pricing_type_id', 'pricing_type_name', 'status', 'start_time_utc',
        'end_time_utc', 'used_seconds', 'hourly_rate_piasters', 'prepaid_seconds',
        'time_cost_piasters', 'orders_total_piasters', 'total_piasters',
        'payment_status', 'customer_id', 'processed_by_user_id',
        'origin_session_id', 'destination_ref', 'notes', 'version', 'legacy_id',
        'created_at', 'updated_at', 'deleted_at',
      ],
      timestampColumns: <String>{
        'start_time_utc', 'end_time_utc', 'created_at', 'updated_at', 'deleted_at',
      },
    ),
    SyncTableSpec(
      tableName: 'lounge_invoices',
      causalOrder: 60,
      supportsFieldMerge: true,
      pullColumns: <String>[
        'id', 'tenant_id', 'branch_id', 'table_label', 'status', 'payment_status',
        'total_piasters', 'paid_cash_piasters', 'paid_digital_piasters',
        'customer_id', 'origin_invoice_id', 'origin_session_id',
        'processed_by_user_id', 'closed_at', 'notes', 'version', 'legacy_id',
        'created_at', 'updated_at', 'deleted_at',
      ],
      timestampColumns: <String>{'closed_at', 'created_at', 'updated_at', 'deleted_at'},
    ),
    SyncTableSpec(
      tableName: 'session_orders',
      causalOrder: 65,
      pullColumns: <String>[
        'id', 'tenant_id', 'session_id', 'menu_item_id', 'item_name_snapshot',
        'unit_price_piasters', 'qty', 'total_piasters', 'modifiers_json',
        'origin_invoice_id', 'processed_by_user_id',
        'created_at', 'updated_at', 'deleted_at',
      ],
      jsonColumns: <String>{'modifiers_json'},
      timestampColumns: <String>{'created_at', 'updated_at', 'deleted_at'},
    ),
    SyncTableSpec(
      tableName: 'lounge_invoice_items',
      causalOrder: 65,
      pullColumns: <String>[
        'id', 'tenant_id', 'lounge_invoice_id', 'menu_item_id',
        'item_name_snapshot', 'unit_price_piasters', 'qty', 'total_piasters',
        'modifiers_json', 'origin_session_id', 'processed_by_user_id',
        'created_at', 'updated_at', 'deleted_at',
      ],
      jsonColumns: <String>{'modifiers_json'},
      timestampColumns: <String>{'created_at', 'updated_at', 'deleted_at'},
    ),
    SyncTableSpec(
      tableName: 'journal_entries',
      causalOrder: 70,
      isAppendOnly: true,
      supportsSoftDelete: false,
      pullColumns: <String>[
        'id', 'tenant_id', 'branch_id', 'entry_kind', 'source_entity_type',
        'source_entity_id', 'reversal_of_id', 'processed_by_user_id', 'memo',
        'posted_at', 'created_at', 'updated_at',
      ],
      timestampColumns: <String>{'posted_at', 'created_at', 'updated_at'},
    ),
    SyncTableSpec(
      tableName: 'journal_lines',
      causalOrder: 75,
      isAppendOnly: true,
      supportsSoftDelete: false,
      pullColumns: <String>[
        'id', 'tenant_id', 'journal_entry_id', 'account_id',
        'amount_piasters', 'line_memo', 'created_at', 'updated_at',
      ],
      timestampColumns: <String>{'created_at', 'updated_at'},
    ),
    SyncTableSpec(
      tableName: 'stock_movements',
      causalOrder: 75,
      isAppendOnly: true,
      supportsSoftDelete: false,
      pullColumns: <String>[
        'id', 'tenant_id', 'branch_id', 'raw_ingredient_id', 'movement_type',
        'qty_delta', 'unit_cost_piasters', 'total_cost_piasters',
        'source_entity_type', 'source_entity_id', 'processed_by_user_id',
        'notes', 'created_at', 'updated_at',
      ],
      scaledQtyColumns: <String>{'qty_delta', 'unit_cost_piasters'},
      timestampColumns: <String>{'created_at', 'updated_at'},
    ),
    SyncTableSpec(
      tableName: 'customer_ledger',
      causalOrder: 75,
      isAppendOnly: true,
      supportsSoftDelete: false,
      pullColumns: <String>[
        'id', 'tenant_id', 'branch_id', 'customer_id', 'entry_type',
        'amount_piasters', 'running_balance_piasters', 'source_entity_type',
        'source_entity_id', 'reversal_of_id', 'processed_by_user_id',
        'description', 'posted_at', 'legacy_id', 'created_at', 'updated_at',
      ],
      timestampColumns: <String>{'posted_at', 'created_at', 'updated_at'},
    ),
    SyncTableSpec(
      tableName: 'daily_financial_summaries',
      causalOrder: 80,
      supportsSoftDelete: false,
      pullColumns: <String>[
        'id', 'tenant_id', 'branch_id', 'summary_date', 'ps_revenue_piasters',
        'lounge_revenue_piasters', 'tournament_revenue_piasters',
        'credit_collected_piasters', 'cogs_piasters', 'expenses_piasters',
        'salaries_piasters', 'waste_piasters', 'net_profit_piasters',
        'sessions_count', 'lounge_count', 'created_at', 'updated_at',
      ],
      timestampColumns: <String>{'created_at', 'updated_at'},
    ),
    SyncTableSpec(
      tableName: 'expenses',
      causalOrder: 80,
      pullColumns: <String>[
        'id', 'tenant_id', 'branch_id', 'category', 'amount_piasters',
        'raw_ingredient_id', 'purchase_qty_base', 'processed_by_user_id',
        'notes', 'is_voided', 'reversal_entry_id', 'occurred_at',
        'legacy_id', 'created_at', 'updated_at', 'deleted_at',
      ],
      scaledQtyColumns: <String>{'purchase_qty_base'},
      boolColumns: <String>{'is_voided'},
      timestampColumns: <String>{'occurred_at', 'created_at', 'updated_at', 'deleted_at'},
    ),
    SyncTableSpec(
      tableName: 'salary_records',
      causalOrder: 80,
      pullColumns: <String>[
        'id', 'tenant_id', 'branch_id', 'employee_user_id',
        'processed_by_user_id', 'record_type', 'amount_piasters',
        'is_settled', 'is_voided', 'notes', 'occurred_at', 'legacy_id',
        'created_at', 'updated_at', 'deleted_at',
      ],
      boolColumns: <String>{'is_settled', 'is_voided'},
      timestampColumns: <String>{'occurred_at', 'created_at', 'updated_at', 'deleted_at'},
    ),
    SyncTableSpec(
      tableName: 'tournaments',
      causalOrder: 60,
      pullColumns: <String>[
        'id', 'tenant_id', 'branch_id', 'public_slug', 'title', 'mode',
        'status', 'entry_fee_piasters', 'max_players', 'groups_count',
        'players_per_group', 'qualifiers_count', 'prizes_json',
        'payment_methods_json', 'is_registration_open', 'is_archived',
        'completed_at', 'legacy_id', 'created_at', 'updated_at', 'deleted_at',
      ],
      boolColumns: <String>{'is_registration_open', 'is_archived'},
      jsonColumns: <String>{'prizes_json', 'payment_methods_json'},
      timestampColumns: <String>{'completed_at', 'created_at', 'updated_at', 'deleted_at'},
    ),
    SyncTableSpec(
      tableName: 'tournament_players',
      causalOrder: 65,
      pullColumns: <String>[
        'id', 'tenant_id', 'tournament_id', 'full_name', 'nickname', 'phone',
        'logo_id', 'approval_status', 'payment_status', 'paid_piasters',
        'sender_number', 'transaction_ref', 'group_index', 'seed_order',
        'created_at', 'updated_at', 'deleted_at',
      ],
      timestampColumns: <String>{'created_at', 'updated_at', 'deleted_at'},
    ),
    SyncTableSpec(
      tableName: 'tournament_matches',
      causalOrder: 70,
      pullColumns: <String>[
        'id', 'tenant_id', 'tournament_id', 'stage', 'group_index',
        'round_number', 'match_order', 'player_a_id', 'player_b_id',
        'score_a', 'score_b', 'penalties_a', 'penalties_b', 'winner_id',
        'is_bye', 'is_completed', 'referee_name', 'next_match_id',
        'next_match_slot', 'played_at', 'created_at', 'updated_at', 'deleted_at',
      ],
      boolColumns: <String>{'is_bye', 'is_completed'},
      timestampColumns: <String>{'played_at', 'created_at', 'updated_at', 'deleted_at'},
    ),
    SyncTableSpec(
      tableName: 'tournament_payments',
      causalOrder: 75,
      isAppendOnly: true,
      supportsSoftDelete: false,
      pullColumns: <String>[
        'id', 'tenant_id', 'tournament_id', 'player_id', 'amount_piasters',
        'method', 'is_archived_sweep', 'processed_by_user_id', 'notes',
        'occurred_at', 'created_at', 'updated_at',
      ],
      boolColumns: <String>{'is_archived_sweep'},
      timestampColumns: <String>{'occurred_at', 'created_at', 'updated_at'},
    ),
    SyncTableSpec(
      tableName: 'audit_logs',
      causalOrder: 90,
      isAppendOnly: true,
      supportsSoftDelete: false,
      cursorTimestampColumn: 'created_at',
      hasUpdatedAt: false,
      pullColumns: <String>[
        'id', 'tenant_id', 'branch_id', 'device_id', 'actor_user_id',
        'action', 'severity', 'entity_type', 'entity_id', 'summary',
        'before_json', 'after_json', 'created_at',
      ],
      jsonColumns: <String>{'before_json', 'after_json'},
      timestampColumns: <String>{'created_at'},
    ),
  ];

  static final Map<String, SyncTableSpec> byName = <String, SyncTableSpec>{
    for (final SyncTableSpec spec in pullTables) spec.tableName: spec,
  };

  static int causalOrderFor(String entityType) {
    if (entityType == 'journal_entry_bundle') return 70;
    return byName[entityType]?.causalOrder ?? 100;
  }

  static bool isAppendOnlyEntity(String entityType) {
    if (entityType == 'journal_entry_bundle') return true;
    return appendOnlyTables.contains(entityType);
  }
}
