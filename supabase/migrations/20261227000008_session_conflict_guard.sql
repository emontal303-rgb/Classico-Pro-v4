-- ============================================================================
-- Classico Pro v4 — Migration 0008: First-Come-First-Served Session Conflict
-- Updates `rpc_push_sync_batch` exception handler so when two employees start
-- the same gaming device simultaneously (violating
-- `uq_sessions_one_running_per_device`), the server returns a clean `conflict`
-- outcome (`SESSION_ALREADY_RUNNING`) instead of a generic error. The losing
-- device immediately pulls the winning running session via delta sync.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.rpc_push_sync_batch(p_ops JSONB)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, app_security
AS $$
DECLARE
  v_tenant_id UUID := app_security.auth_tenant_id();
  v_op JSONB;
  v_results JSONB := '[]'::jsonb;
  v_mutation_id TEXT;
  v_entity_type TEXT;
  v_entity_id UUID;
  v_operation TEXT;
  v_payload JSONB;
  v_cols TEXT;
  v_updates TEXT;
  v_existing_version INTEGER;
  v_incoming_version INTEGER;
  v_existing_status TEXT;
  v_line JSONB;
  v_line_sum BIGINT;
  v_entry_id UUID;
  v_constraint TEXT;
  v_allowed_mutable CONSTANT TEXT[] := ARRAY[
    'branches', 'device_pricing_types', 'gaming_devices', 'users',
    'raw_ingredients', 'menu_items', 'recipes', 'recipe_items',
    'customers', 'sessions', 'session_orders',
    'lounge_invoices', 'lounge_invoice_items',
    'ledger_accounts', 'daily_financial_summaries',
    'expenses', 'salary_records',
    'tournaments', 'tournament_players', 'tournament_matches'
  ];
  v_allowed_append CONSTANT TEXT[] := ARRAY[
    'stock_movements', 'customer_ledger', 'tournament_payments', 'audit_logs'
  ];
BEGIN
  IF v_tenant_id IS NULL OR NOT app_security.auth_is_active_device() THEN
    RAISE EXCEPTION 'UNAUTHORIZED_DEVICE';
  END IF;

  IF NOT app_security.auth_can_write_operational() THEN
    RAISE EXCEPTION 'FORBIDDEN_READ_ONLY_DEVICE';
  END IF;

  IF p_ops IS NULL OR jsonb_typeof(p_ops) <> 'array' THEN
    RAISE EXCEPTION 'INVALID_BATCH_PAYLOAD';
  END IF;

  IF jsonb_array_length(p_ops) > 50 THEN
    RAISE EXCEPTION 'BATCH_LIMIT_EXCEEDED: Max 50 operations per RPC call.';
  END IF;

  FOR v_op IN SELECT value FROM jsonb_array_elements(p_ops)
  LOOP
    v_mutation_id := NULLIF(TRIM(COALESCE(v_op ->> 'mutation_id', '')), '');
    v_entity_type := LOWER(TRIM(COALESCE(v_op ->> 'entity_type', '')));
    v_operation := LOWER(TRIM(COALESCE(v_op ->> 'operation', 'upsert')));
    v_payload := COALESCE(v_op -> 'payload', '{}'::jsonb);

    IF v_mutation_id IS NULL
       OR v_mutation_id !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN
      v_results := v_results || jsonb_build_object(
        'mutation_id', COALESCE(v_mutation_id, ''),
        'status', 'error',
        'retryable', FALSE,
        'code', 'INVALID_MUTATION_ID',
        'message', 'Missing or invalid UUID mutation_id'
      );
      CONTINUE;
    END IF;

    IF EXISTS (
      SELECT 1 FROM public.processed_mutations pm
      WHERE pm.tenant_id = v_tenant_id AND pm.mutation_id = v_mutation_id::uuid
    ) THEN
      v_results := v_results || jsonb_build_object(
        'mutation_id', v_mutation_id,
        'status', 'duplicate',
        'server_now_utc', NOW()
      );
      CONTINUE;
    END IF;

    BEGIN
      IF (v_payload ? 'tenant_id')
         AND NULLIF(TRIM(v_payload ->> 'tenant_id'), '')::uuid IS DISTINCT FROM v_tenant_id THEN
        RAISE EXCEPTION 'CROSS_TENANT_WRITE_BLOCKED';
      END IF;

      v_payload := jsonb_set(v_payload, '{tenant_id}', to_jsonb(v_tenant_id::text), TRUE);

      IF v_entity_type = 'journal_entry_bundle' AND v_operation = 'rpc' THEN
        IF NOT (v_payload ? 'entry') OR jsonb_typeof(v_payload -> 'lines') <> 'array' THEN
          RAISE EXCEPTION 'INVALID_JOURNAL_BUNDLE';
        END IF;
        v_line_sum := 0;
        FOR v_line IN SELECT value FROM jsonb_array_elements(v_payload -> 'lines')
        LOOP
          v_line_sum := v_line_sum + COALESCE((v_line ->> 'amount_piasters')::bigint, 0);
        END LOOP;
        IF jsonb_array_length(v_payload -> 'lines') < 2 OR v_line_sum <> 0 THEN
          RAISE EXCEPTION 'UNBALANCED_JOURNAL_BUNDLE: sum=%', v_line_sum;
        END IF;

        v_entry_id := ((v_payload -> 'entry') ->> 'id')::uuid;
        INSERT INTO public.journal_entries (
          id, tenant_id, branch_id, entry_kind, source_entity_type,
          source_entity_id, reversal_of_id, processed_by_user_id, memo, posted_at
        )
        VALUES (
          v_entry_id,
          v_tenant_id,
          NULLIF((v_payload -> 'entry') ->> 'branch_id', '')::uuid,
          (v_payload -> 'entry') ->> 'entry_kind',
          (v_payload -> 'entry') ->> 'source_entity_type',
          NULLIF((v_payload -> 'entry') ->> 'source_entity_id', '')::uuid,
          NULLIF((v_payload -> 'entry') ->> 'reversal_of_id', '')::uuid,
          ((v_payload -> 'entry') ->> 'processed_by_user_id')::uuid,
          COALESCE((v_payload -> 'entry') ->> 'memo', ''),
          COALESCE(((v_payload -> 'entry') ->> 'posted_at')::timestamptz, NOW())
        );

        FOR v_line IN SELECT value FROM jsonb_array_elements(v_payload -> 'lines')
        LOOP
          INSERT INTO public.journal_lines (
            id, tenant_id, journal_entry_id, account_id, amount_piasters, line_memo
          )
          VALUES (
            (v_line ->> 'id')::uuid,
            v_tenant_id,
            v_entry_id,
            (v_line ->> 'account_id')::uuid,
            (v_line ->> 'amount_piasters')::bigint,
            COALESCE(v_line ->> 'line_memo', '')
          );
        END LOOP;

      ELSIF v_entity_type = ANY(v_allowed_append) THEN
        IF v_operation <> 'upsert' THEN
          RAISE EXCEPTION 'APPEND_ONLY_TABLE: %', v_entity_type;
        END IF;

        SELECT string_agg(quote_ident(c.column_name), ', ' ORDER BY c.ordinal_position)
        INTO v_cols
        FROM information_schema.columns c
        WHERE c.table_schema = 'public'
          AND c.table_name = v_entity_type
          AND c.column_name <> 'created_at'
          AND c.column_name <> 'updated_at'
          AND (v_payload ? c.column_name);

        IF v_cols IS NULL OR v_cols = '' THEN
          RAISE EXCEPTION 'EMPTY_SYNC_COLUMNS';
        END IF;

        EXECUTE format(
          'INSERT INTO public.%I (%s) SELECT %s FROM jsonb_populate_record(NULL::public.%I, $1) ON CONFLICT (id) DO NOTHING',
          v_entity_type, v_cols, v_cols, v_entity_type
        ) USING v_payload;

      ELSIF v_entity_type = ANY(v_allowed_mutable) THEN
        v_entity_id := NULLIF(TRIM(COALESCE(v_op ->> 'entity_id', v_payload ->> 'id', '')), '')::uuid;
        IF v_entity_id IS NULL THEN
          RAISE EXCEPTION 'MISSING_ENTITY_ID';
        END IF;

        IF v_operation = 'delete' THEN
          EXECUTE format(
            'UPDATE public.%I SET deleted_at = NOW(), updated_at = NOW() WHERE tenant_id = $1 AND id = $2',
            v_entity_type
          ) USING v_tenant_id, v_entity_id;
        ELSE
          IF v_entity_type IN ('sessions', 'lounge_invoices') THEN
            v_incoming_version := COALESCE((v_payload ->> 'version')::integer, 1);
            EXECUTE format(
              'SELECT version, status FROM public.%I WHERE tenant_id = $1 AND id = $2',
              v_entity_type
            ) INTO v_existing_version, v_existing_status USING v_tenant_id, v_entity_id;

            IF v_existing_version IS NOT NULL AND (
              v_existing_version > v_incoming_version
              OR (v_existing_status IN ('closed', 'transferred', 'voided')
                  AND (v_payload ->> 'status') IN ('open', 'running'))
            ) THEN
              v_results := v_results || jsonb_build_object(
                'mutation_id', v_mutation_id,
                'status', 'conflict',
                'entity_type', v_entity_type,
                'entity_id', v_entity_id,
                'server_version', v_existing_version,
                'server_status', v_existing_status,
                'server_now_utc', NOW()
              );
              CONTINUE;
            END IF;
          END IF;

          SELECT
            string_agg(quote_ident(c.column_name), ', ' ORDER BY c.ordinal_position),
            string_agg(
              format('%I = EXCLUDED.%I', c.column_name, c.column_name),
              ', ' ORDER BY c.ordinal_position
            ) FILTER (WHERE c.column_name NOT IN ('id', 'tenant_id', 'created_at', 'updated_at'))
          INTO v_cols, v_updates
          FROM information_schema.columns c
          WHERE c.table_schema = 'public'
            AND c.table_name = v_entity_type
            AND c.column_name <> 'created_at'
            AND c.column_name <> 'updated_at'
            AND (v_payload ? c.column_name);

          IF v_cols IS NULL OR v_updates IS NULL THEN
            RAISE EXCEPTION 'EMPTY_SYNC_COLUMNS';
          END IF;

          EXECUTE format(
            'INSERT INTO public.%I (%s) SELECT %s FROM jsonb_populate_record(NULL::public.%I, $1) '
            'ON CONFLICT (id) DO UPDATE SET %s, updated_at = NOW() '
            'WHERE public.%I.tenant_id = $2',
            v_entity_type, v_cols, v_cols, v_entity_type, v_updates, v_entity_type
          ) USING v_payload, v_tenant_id;
        END IF;

      ELSE
        RAISE EXCEPTION 'DISALLOWED_SYNC_ENTITY: %', v_entity_type;
      END IF;

      INSERT INTO public.processed_mutations (tenant_id, mutation_id, entity_type, result_json)
      VALUES (
        v_tenant_id,
        v_mutation_id::uuid,
        v_entity_type,
        jsonb_build_object('ok', TRUE, 'operation', v_operation)
      );

      v_results := v_results || jsonb_build_object(
        'mutation_id', v_mutation_id,
        'status', 'applied',
        'server_now_utc', NOW()
      );

    EXCEPTION WHEN unique_violation THEN
      GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
      IF v_entity_type = 'sessions'
         AND v_constraint = 'uq_sessions_one_running_per_device' THEN
        -- First-come-first-served: device is already running from another station!
        v_results := v_results || jsonb_build_object(
          'mutation_id', v_mutation_id,
          'status', 'conflict',
          'code', 'SESSION_ALREADY_RUNNING',
          'entity_type', v_entity_type,
          'entity_id', v_entity_id,
          'message', 'هذا الجهاز يعمل بالفعل عند موظف آخر.',
          'server_now_utc', NOW()
        );
      ELSE
        v_results := v_results || jsonb_build_object(
          'mutation_id', v_mutation_id,
          'status', 'error',
          'retryable', FALSE,
          'code', SQLSTATE,
          'message', LEFT(SQLERRM, 240)
        );
      END IF;

    WHEN OTHERS THEN
      v_results := v_results || jsonb_build_object(
        'mutation_id', v_mutation_id,
        'status', 'error',
        'retryable', SQLSTATE IN ('40001', '40P01', '55P03', '57014', '08006', '08003'),
        'code', SQLSTATE,
        'message', LEFT(SQLERRM, 240)
      );
    END;
  END LOOP;

  RETURN jsonb_build_object(
    'ok', TRUE,
    'server_now_utc', NOW(),
    'results', v_results
  );
END;
$$;

REVOKE EXECUTE ON FUNCTION public.rpc_push_sync_batch(JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rpc_push_sync_batch(JSONB) TO authenticated;

NOTIFY pgrst, 'reload schema';
