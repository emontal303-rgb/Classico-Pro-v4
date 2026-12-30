// Transforms legacy gaming devices, open running sessions, and closed history
// sessions with balanced double-entry journal lines (`4010` time / `4020` cafe).

import {
  detUuid,
  egpToPiasters,
  normalizeDeviceCategory,
  normalizeIsoUtc,
  piastersToJsonInt,
} from './migration_utils.mjs';

export function buildDevicesAndSessionsRows({
  legacy,
  tenantId,
  branchId,
  menuIdByLegacy,
  defaultAdminUserId,
  resolveUserId,
  nowIso,
  stats,
  warnings,
}) {
  const devicesRaw = Array.isArray(legacy.classico_devices) ? legacy.classico_devices : [];
  const gamingDevices = [];
  const deviceByName = new Map();
  const sessions = [];
  const sessionOrders = [];
  const journalEntries = [];
  const journalLines = [];

  for (let i = 0; i < devicesRaw.length; i++) {
    const d = devicesRaw[i];
    const legId = String(d.id ?? `dev_${i}`);
    const id = detUuid(tenantId, `device:${legId}`);
    const devName = String(d.name || `Device ${i + 1}`).trim();
    gamingDevices.push({
      id,
      tenant_id: tenantId,
      branch_id: branchId,
      name: devName,
      category: normalizeDeviceCategory(devName),
      pricing_type_id: null,
      hourly_rate_piasters: piastersToJsonInt(egpToPiasters(d.hourPrice)),
      sort_order: i + 1,
      is_active: true,
      legacy_id: legId,
      created_at: nowIso,
      updated_at: nowIso,
      deleted_at: null,
    });
    deviceByName.set(devName.toLowerCase(), { id, name: devName });

    if (String(d.status || '').toLowerCase() === 'running' && d.startTime) {
      const sid = detUuid(tenantId, `session_open:${legId}`);
      const orders = Array.isArray(d.orders) ? d.orders : [];
      let ordersTotalP = 0n;
      for (let oi = 0; oi < orders.length; oi++) {
        const o = orders[oi];
        const qty = Math.max(1, Math.trunc(Number(o.qty || 1)));
        const unitP = egpToPiasters(o.price);
        const lineP = o.total !== undefined ? egpToPiasters(o.total) : unitP * BigInt(qty);
        ordersTotalP += lineP;
        sessionOrders.push({
          id: detUuid(tenantId, `sorder_open:${sid}:${oi}`),
          tenant_id: tenantId,
          session_id: sid,
          menu_item_id: o.itemId ? (menuIdByLegacy.get(String(o.itemId)) ?? null) : null,
          item_name_snapshot: String(o.name || 'طلب').trim(),
          unit_price_piasters: piastersToJsonInt(unitP),
          qty,
          total_piasters: piastersToJsonInt(lineP),
          modifiers_json: [],
          origin_invoice_id: null,
          processed_by_user_id: defaultAdminUserId,
          created_at: normalizeIsoUtc(d.startTime, nowIso),
          updated_at: nowIso,
          deleted_at: null,
        });
      }
      sessions.push({
        id: sid,
        tenant_id: tenantId,
        branch_id: branchId,
        gaming_device_id: id,
        gaming_device_name: devName,
        pricing_type_id: null,
        pricing_type_name: '',
        status: 'running',
        start_time_utc: normalizeIsoUtc(d.startTime, nowIso),
        end_time_utc: null,
        used_seconds: Math.max(0, Math.trunc(Number(d.usedTimeSeconds || 0))),
        hourly_rate_piasters: piastersToJsonInt(egpToPiasters(d.hourPrice)),
        prepaid_seconds: Math.max(0, Math.trunc(Number(d.prepaidSeconds || 0))),
        time_cost_piasters: 0,
        orders_total_piasters: piastersToJsonInt(ordersTotalP),
        total_piasters: piastersToJsonInt(ordersTotalP),
        payment_status: 'open',
        customer_id: null,
        processed_by_user_id: defaultAdminUserId,
        origin_session_id: null,
        destination_ref: null,
        notes: 'جلسة مفتوحة مرحّلة من النسخة القديمة',
        version: 1,
        legacy_id: `open:${legId}`,
        created_at: normalizeIsoUtc(d.startTime, nowIso),
        updated_at: nowIso,
        deleted_at: null,
      });
    }
  }

  const histRaw = Array.isArray(legacy.classico_history) ? legacy.classico_history : [];
  for (let i = 0; i < histRaw.length; i++) {
    const h = histRaw[i];
    const devName = String(h.deviceName || 'جهاز محذوف').trim();
    const devKey = devName.toLowerCase();
    let dev = deviceByName.get(devKey);
    if (!dev) {
      const synthDevId = detUuid(tenantId, `device_synth:${devKey}`);
      gamingDevices.push({
        id: synthDevId,
        tenant_id: tenantId,
        branch_id: branchId,
        name: devName,
        category: normalizeDeviceCategory(devName),
        pricing_type_id: null,
        hourly_rate_piasters: piastersToJsonInt(egpToPiasters(h.hourPrice)),
        sort_order: gamingDevices.length + 1,
        is_active: false,
        legacy_id: `synth:${devKey}`,
        created_at: nowIso,
        updated_at: nowIso,
        deleted_at: nowIso,
      });
      dev = { id: synthDevId, name: devName };
      deviceByName.set(devKey, dev);
      stats.synthesizedDevices += 1;
    }

    const usedSec = Math.max(0, Math.trunc(Number(h.usedTimeSeconds || 0)));
    if (usedSec > 86400) stats.longSessionsOver24h += 1;
    const timeCostP = egpToPiasters(h.timeCost);
    const ordersCostP = egpToPiasters(h.ordersCost);
    const totalP = egpToPiasters(h.totalCost);
    const startUtc = normalizeIsoUtc(h.startTime || h.timestamp, nowIso);
    const endUtc = normalizeIsoUtc(h.endTime || h.timestamp, startUtc);
    const sid = detUuid(tenantId, `session_hist:${i}:${devKey}:${startUtc}:${endUtc}:${totalP}`);
    const actorId = resolveUserId(h.processedBy);

    sessions.push({
      id: sid,
      tenant_id: tenantId,
      branch_id: branchId,
      gaming_device_id: dev.id,
      gaming_device_name: dev.name,
      pricing_type_id: null,
      pricing_type_name: '',
      status: 'closed',
      start_time_utc: startUtc,
      end_time_utc: endUtc,
      used_seconds: usedSec,
      hourly_rate_piasters: piastersToJsonInt(egpToPiasters(h.hourPrice)),
      prepaid_seconds: 0,
      time_cost_piasters: piastersToJsonInt(timeCostP),
      orders_total_piasters: piastersToJsonInt(ordersCostP),
      total_piasters: piastersToJsonInt(totalP),
      payment_status: 'cash',
      customer_id: null,
      processed_by_user_id: actorId,
      origin_session_id: null,
      destination_ref: null,
      notes: usedSec > 86400 ? `Legacy long session (${(usedSec / 3600).toFixed(1)}h)` : null,
      version: 1,
      legacy_id: `hist:${i}`,
      created_at: endUtc,
      updated_at: nowIso,
      deleted_at: null,
    });

    const hOrders = Array.isArray(h.orders) ? h.orders : [];
    for (let oi = 0; oi < hOrders.length; oi++) {
      const o = hOrders[oi];
      const qty = Math.max(1, Math.trunc(Number(o.qty || 1)));
      const unitP = egpToPiasters(o.price);
      const lineP = o.total !== undefined ? egpToPiasters(o.total) : unitP * BigInt(qty);
      sessionOrders.push({
        id: detUuid(tenantId, `sorder_hist:${sid}:${oi}`),
        tenant_id: tenantId,
        session_id: sid,
        menu_item_id: o.itemId ? (menuIdByLegacy.get(String(o.itemId)) ?? null) : null,
        item_name_snapshot: String(o.name || 'طلب').trim(),
        unit_price_piasters: piastersToJsonInt(unitP),
        qty,
        total_piasters: piastersToJsonInt(lineP),
        modifiers_json: [],
        origin_invoice_id: null,
        processed_by_user_id: actorId,
        created_at: endUtc,
        updated_at: nowIso,
        deleted_at: null,
      });
    }

    if (totalP > 0n) {
      const jeId = detUuid(tenantId, `je_sess:${sid}`);
      journalEntries.push({
        id: jeId,
        tenant_id: tenantId,
        branch_id: branchId,
        entry_kind: 'session_sale',
        source_entity_type: 'session',
        source_entity_id: sid,
        reversal_of_id: null,
        processed_by_user_id: actorId,
        memo: `جلسة مرحّلة (${dev.name})`,
        posted_at: endUtc,
        created_at: endUtc,
        updated_at: nowIso,
      });
      journalLines.push({
        id: detUuid(tenantId, `jl:${jeId}:dr`),
        tenant_id: tenantId,
        journal_entry_id: jeId,
        account_code: '1010',
        amount_piasters: piastersToJsonInt(totalP),
        line_memo: 'تحصيل جلسة مرحّلة',
        created_at: endUtc,
        updated_at: nowIso,
      });
      if (timeCostP > 0n) {
        journalLines.push({
          id: detUuid(tenantId, `jl:${jeId}:cr_ps`),
          tenant_id: tenantId,
          journal_entry_id: jeId,
          account_code: '4010',
          amount_piasters: piastersToJsonInt(-timeCostP),
          line_memo: 'إيراد وقت مرحّل',
          created_at: endUtc,
          updated_at: nowIso,
        });
      }
      const cafePart = totalP - timeCostP;
      if (cafePart !== 0n) {
        journalLines.push({
          id: detUuid(tenantId, `jl:${jeId}:cr_cafe`),
          tenant_id: tenantId,
          journal_entry_id: jeId,
          account_code: '4020',
          amount_piasters: piastersToJsonInt(-cafePart),
          line_memo: 'طلبات جلسة مرحّلة',
          created_at: endUtc,
          updated_at: nowIso,
        });
      }
    }
  }
  if (stats.longSessionsOver24h > 0) {
    warnings.push(`Preserved ${stats.longSessionsOver24h} legacy session(s) exceeding 24h verbatim (review recommended).`);
  }

  return { gamingDevices, sessions, sessionOrders, journalEntries, journalLines };
}
