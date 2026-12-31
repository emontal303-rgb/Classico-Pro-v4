import 'dart:convert';

import 'package:classico_pro/core/database/app_database.dart';
import 'package:drift/drift.dart';

/// Persists friendly ingredient display units (`bag` فتلة, `cup` كوب, etc.)
/// inside `tenants.settings_json['ingredient_display_units']` so Drift &
/// Supabase schemas remain 100% compatible with zero breaking migrations.
abstract final class DisplayUnitStore {
  static const String _jsonKey = 'ingredient_display_units';

  static Future<Map<String, String>> load(
    AppDatabase db,
    String tenantId,
  ) async {
    final TenantRow? tenant = await (db.select(
      db.tenants,
    )..where(($TenantsTable t) => t.id.equals(tenantId))).getSingleOrNull();
    if (tenant == null || tenant.settingsJson.trim().isEmpty) {
      return const <String, String>{};
    }
    try {
      final Object? decoded = jsonDecode(tenant.settingsJson);
      if (decoded is! Map<String, dynamic>) return const <String, String>{};
      final Object? raw = decoded[_jsonKey];
      if (raw is! Map) return const <String, String>{};
      return raw.map(
        (Object? k, Object? v) => MapEntry<String, String>(
          k.toString(),
          v.toString(),
        ),
      );
    } on FormatException {
      return const <String, String>{};
    }
  }

  static Future<void> save(
    AppDatabase db,
    String tenantId,
    String ingredientId,
    String displayUnitKey,
  ) async {
    final TenantRow? tenant = await (db.select(
      db.tenants,
    )..where(($TenantsTable t) => t.id.equals(tenantId))).getSingleOrNull();
    if (tenant == null) return;

    Map<String, dynamic> settings = <String, dynamic>{};
    if (tenant.settingsJson.trim().isNotEmpty) {
      try {
        final Object? decoded = jsonDecode(tenant.settingsJson);
        if (decoded is Map<String, dynamic>) settings = decoded;
      } on FormatException {
        settings = <String, dynamic>{};
      }
    }
    final Map<String, dynamic> map = settings[_jsonKey] is Map
        ? Map<String, dynamic>.from(settings[_jsonKey] as Map)
        : <String, dynamic>{};
    map[ingredientId] = displayUnitKey;
    settings[_jsonKey] = map;

    await (db.update(
      db.tenants,
    )..where(($TenantsTable t) => t.id.equals(tenantId))).write(
      TenantsCompanion(
        settingsJson: Value<String>(jsonEncode(settings)),
        updatedAt: Value<DateTime>(DateTime.now().toUtc()),
      ),
    );
  }
}
