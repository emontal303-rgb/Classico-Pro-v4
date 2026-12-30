import 'package:classico_pro/core/backup/legacy_v3_models.dart';
import 'package:classico_pro/core/backup/legacy_v3_money_utils.dart';

/// Builds gaming devices, open & closed sessions, session orders, and journals.
abstract final class LegacyV3SessionsTransform {
  static Map<String, List<Map<String, Object?>>> build({
    required Map<String, Object?> legacy,
    required String tenantId,
    required String branchId,
    required Map<String, String> menuIdByLegacy,
    required String defaultAdminUserId,
    required String Function(Object? rawName) resolveUserId,
    required String nowIso,
    required List<String> warnings,
    required List<Map<String, Object?>> journalEntries,
    required List<Map<String, Object?>> journalLines,
    required String Function(String code) accountIdForCode,
  }) {
    final List<Map<String, Object?>> devices = <Map<String, Object?>>[];
    final Map<String, ({String id, String name})> byName =
        <String, ({String id, String name})>{};
    final List<Map<String, Object?>> sessions = <Map<String, Object?>>[];
    final List<Map<String, Object?>> orders = <Map<String, Object?>>[];

    final List<Map<String, Object?>> devicesRaw =
        _asList(legacy['classico_devices'])
            .whereType<Map<String, Object?>>()
            .toList();
    for (int i = 0; i < devicesRaw.length; i++) {
      final Map<String, Object?> d = devicesRaw[i];
      final String legId = (d['id'] ?? 'dev_$i').toString();
      final String id = LegacyV3MoneyUtils.detUuid(tenantId, 'device:$legId');
      final String name = (d['name'] ?? 'Device ${i + 1}').toString().trim();
      final int rate = LegacyV3MoneyUtils.egpToPiasters(d['hourPrice']);
      devices.add(<String, Object?>{
        'id': id, 'tenant_id': tenantId, 'branch_id': branchId, 'name': name,
        'category': LegacyV3MoneyUtils.normalizeDeviceCategory(name),
        'pricing_type_id': null, 'hourly_rate_piasters': rate,
        'sort_order': i + 1, 'is_active': 1, 'legacy_id': legId,
        'created_at': nowIso, 'updated_at': nowIso, 'deleted_at': null,
      });
      byName[name.toLowerCase()] = (id: id, name: name);

      if ((d['status'] ?? '').toString().toLowerCase() == 'running' &&
          d['startTime'] != null) {
        final String sid =
            LegacyV3MoneyUtils.detUuid(tenantId, 'session_open:$legId');
        final String startUtc =
            LegacyV3MoneyUtils.normalizeIsoUtc(d['startTime'], nowIso);
        final int ordersTotal = appendLegacyOrders(
          rawOrders: _asList(d['orders']),
          tenantId: tenantId, parentId: sid, parentKey: 'session_id',
          idPrefix: 'sorder_open', menuIdByLegacy: menuIdByLegacy,
          actorId: defaultAdminUserId, createdAt: startUtc, nowIso: nowIso,
          target: orders, originKey: 'origin_invoice_id',
        );
        sessions.add(<String, Object?>{
          'id': sid, 'tenant_id': tenantId, 'branch_id': branchId,
          'gaming_device_id': id, 'gaming_device_name': name,
          'pricing_type_id': null, 'pricing_type_name': '', 'status': 'running',
          'start_time_utc': startUtc, 'end_time_utc': null,
          'used_seconds': (d['usedTimeSeconds'] as num?)?.toInt().clamp(0, 1 << 30) ?? 0,
          'hourly_rate_piasters': rate,
          'prepaid_seconds': (d['prepaidSeconds'] as num?)?.toInt().clamp(0, 1 << 30) ?? 0,
          'time_cost_piasters': 0, 'orders_total_piasters': ordersTotal,
          'total_piasters': ordersTotal, 'payment_status': 'open',
          'customer_id': null, 'processed_by_user_id': defaultAdminUserId,
          'origin_session_id': null, 'destination_ref': null,
          'notes': 'جلسة مفتوحة مرحّلة من النسخة القديمة', 'version': 1,
          'legacy_id': 'open:$legId', 'created_at': startUtc,
          'updated_at': nowIso, 'deleted_at': null,
        });
      }
    }

    int longSessions = 0;
    final List<Map<String, Object?>> histRaw =
        _asList(legacy['classico_history'])
            .whereType<Map<String, Object?>>()
            .toList();
    for (int i = 0; i < histRaw.length; i++) {
      final Map<String, Object?> h = histRaw[i];
      final String devName = (h['deviceName'] ?? 'جهاز محذوف').toString().trim();
      final String devKey = devName.toLowerCase();
      ({String id, String name})? dev = byName[devKey];
      if (dev == null) {
        final String synthId =
            LegacyV3MoneyUtils.detUuid(tenantId, 'device_synth:$devKey');
        devices.add(<String, Object?>{
          'id': synthId, 'tenant_id': tenantId, 'branch_id': branchId,
          'name': devName,
          'category': LegacyV3MoneyUtils.normalizeDeviceCategory(devName),
          'pricing_type_id': null,
          'hourly_rate_piasters': LegacyV3MoneyUtils.egpToPiasters(h['hourPrice']),
          'sort_order': devices.length + 1, 'is_active': 0,
          'legacy_id': 'synth:$devKey', 'created_at': nowIso,
          'updated_at': nowIso, 'deleted_at': nowIso,
        });
        dev = (id: synthId, name: devName);
        byName[devKey] = dev;
      }
      final int usedSec =
          (h['usedTimeSeconds'] as num?)?.toInt().clamp(0, 1 << 30) ?? 0;
      if (usedSec > 86400) longSessions++;
      final int timeCost = LegacyV3MoneyUtils.egpToPiasters(h['timeCost']);
      final int ordersCost = LegacyV3MoneyUtils.egpToPiasters(h['ordersCost']);
      final int total = LegacyV3MoneyUtils.egpToPiasters(h['totalCost']);
      final String startUtc = LegacyV3MoneyUtils.normalizeIsoUtc(
        h['startTime'] ?? h['timestamp'], nowIso,
      );
      final String endUtc = LegacyV3MoneyUtils.normalizeIsoUtc(
        h['endTime'] ?? h['timestamp'], startUtc,
      );
      final String sid = LegacyV3MoneyUtils.detUuid(
        tenantId, 'session_hist:$i:$devKey:$startUtc:$endUtc:$total',
      );
      final String actorId = resolveUserId(h['processedBy']);

      sessions.add(<String, Object?>{
        'id': sid, 'tenant_id': tenantId, 'branch_id': branchId,
        'gaming_device_id': dev.id, 'gaming_device_name': dev.name,
        'pricing_type_id': null, 'pricing_type_name': '', 'status': 'closed',
        'start_time_utc': startUtc, 'end_time_utc': endUtc,
        'used_seconds': usedSec,
        'hourly_rate_piasters': LegacyV3MoneyUtils.egpToPiasters(h['hourPrice']),
        'prepaid_seconds': 0, 'time_cost_piasters': timeCost,
        'orders_total_piasters': ordersCost, 'total_piasters': total,
        'payment_status': 'cash', 'customer_id': null,
        'processed_by_user_id': actorId, 'origin_session_id': null,
        'destination_ref': null,
        'notes': usedSec > 86400
            ? 'جلسة قديمة طويلة (${(usedSec / 3600).toStringAsFixed(1)} ساعة)'
            : null,
        'version': 1, 'legacy_id': 'hist:$i', 'created_at': endUtc,
        'updated_at': nowIso, 'deleted_at': null,
      });
      appendLegacyOrders(
        rawOrders: _asList(h['orders']),
        tenantId: tenantId, parentId: sid, parentKey: 'session_id',
        idPrefix: 'sorder_hist', menuIdByLegacy: menuIdByLegacy,
        actorId: actorId, createdAt: endUtc, nowIso: nowIso,
        target: orders, originKey: 'origin_invoice_id',
      );
      if (total > 0) {
        final String jeId = LegacyV3MoneyUtils.detUuid(tenantId, 'je_sess:$sid');
        journalEntries.add(<String, Object?>{
          'id': jeId, 'tenant_id': tenantId, 'branch_id': branchId,
          'entry_kind': 'session_sale', 'source_entity_type': 'session',
          'source_entity_id': sid, 'reversal_of_id': null,
          'processed_by_user_id': actorId,
          'memo': 'جلسة مرحّلة (${dev.name})',
          'posted_at': endUtc, 'created_at': endUtc, 'updated_at': nowIso,
        });
        journalLines.add(<String, Object?>{
          'id': LegacyV3MoneyUtils.detUuid(tenantId, 'jl:$jeId:dr'),
          'tenant_id': tenantId, 'journal_entry_id': jeId,
          'account_id': accountIdForCode('1010'), 'amount_piasters': total,
          'line_memo': 'تحصيل جلسة مرحّلة',
          'created_at': endUtc, 'updated_at': nowIso,
        });
        if (timeCost > 0) {
          journalLines.add(<String, Object?>{
            'id': LegacyV3MoneyUtils.detUuid(tenantId, 'jl:$jeId:cr_ps'),
            'tenant_id': tenantId, 'journal_entry_id': jeId,
            'account_id': accountIdForCode('4010'), 'amount_piasters': -timeCost,
            'line_memo': 'إيراد وقت مرحّل',
            'created_at': endUtc, 'updated_at': nowIso,
          });
        }
        final int cafePart = total - timeCost;
        if (cafePart != 0) {
          journalLines.add(<String, Object?>{
            'id': LegacyV3MoneyUtils.detUuid(tenantId, 'jl:$jeId:cr_cafe'),
            'tenant_id': tenantId, 'journal_entry_id': jeId,
            'account_id': accountIdForCode('4020'), 'amount_piasters': -cafePart,
            'line_memo': 'طلبات جلسة مرحّلة',
            'created_at': endUtc, 'updated_at': nowIso,
          });
        }
      }
    }
    if (longSessions > 0) {
      warnings.add('تم حفظ $longSessions جلسة طويلة (>24 ساعة) كما هي للمراجعة.');
    }

    return <String, List<Map<String, Object?>>>{
      'gaming_devices': devices,
      'sessions': sessions,
      'session_orders': orders,
    };
  }

  static List<Object?> _asList(Object? raw) =>
      raw is List<Object?> ? raw : const <Object?>[];
}
