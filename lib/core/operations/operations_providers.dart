import 'dart:async';

import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/accounting/reversal_service.dart';
import 'package:classico_pro/core/accounting/voucher_reversal_helper.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/inventory/inventory_bom_service.dart';
import 'package:classico_pro/core/transfers/customer_account_service.dart';
import 'package:classico_pro/core/transfers/invoice_settlement_service.dart';
import 'package:classico_pro/core/transfers/invoice_transfer_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shared singleton domain service providers wired to the Drift `AppDatabase`.
final Provider<PostingService> postingServiceProvider =
    Provider<PostingService>(
      (Ref ref) => PostingService(ref.watch(appDatabaseProvider)),
    );

final Provider<ReversalService> reversalServiceProvider =
    Provider<ReversalService>(
      (Ref ref) => ReversalService(
        ref.watch(appDatabaseProvider),
        ref.watch(postingServiceProvider),
      ),
    );

final Provider<VoucherReversalHelper> voucherReversalHelperProvider =
    Provider<VoucherReversalHelper>(
      (Ref ref) => VoucherReversalHelper(
        ref.watch(appDatabaseProvider),
        ref.watch(reversalServiceProvider),
      ),
    );

final Provider<InventoryBomService> inventoryBomServiceProvider =
    Provider<InventoryBomService>(
      (Ref ref) => InventoryBomService(
        ref.watch(appDatabaseProvider),
        ref.watch(postingServiceProvider),
      ),
    );

final Provider<InvoiceSettlementService> invoiceSettlementServiceProvider =
    Provider<InvoiceSettlementService>(
      (Ref ref) => InvoiceSettlementService(
        db: ref.watch(appDatabaseProvider),
        posting: ref.watch(postingServiceProvider),
        inventory: ref.watch(inventoryBomServiceProvider),
      ),
    );

final Provider<InvoiceTransferService> invoiceTransferServiceProvider =
    Provider<InvoiceTransferService>(
      (Ref ref) => InvoiceTransferService(
        db: ref.watch(appDatabaseProvider),
        posting: ref.watch(postingServiceProvider),
        inventory: ref.watch(inventoryBomServiceProvider),
      ),
    );

final Provider<CustomerAccountService> customerAccountServiceProvider =
    Provider<CustomerAccountService>(
      (Ref ref) => CustomerAccountService(
        db: ref.watch(appDatabaseProvider),
        posting: ref.watch(postingServiceProvider),
        inventory: ref.watch(inventoryBomServiceProvider),
      ),
    );

/// Single shared 1-second timer driving isolated per-device `ValueNotifier`
/// tickers (`AGENTS.md` §4 & `MASTER_PLAN.md` §8) so 20+ running rooms never
/// rebuild the entire screen every second.
class RoomTickerHub {
  RoomTickerHub({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final Map<String, ValueNotifier<DateTime>> _notifiers =
      <String, ValueNotifier<DateTime>>{};
  Timer? _timer;

  ValueNotifier<DateTime> notifierFor(String deviceId) {
    final ValueNotifier<DateTime> existing = _notifiers.putIfAbsent(
      deviceId,
      () => ValueNotifier<DateTime>(_clock().toUtc()),
    );
    _ensureTimer();
    return existing;
  }

  void syncActiveDevices(Iterable<String> activeDeviceIds) {
    final Set<String> keep = activeDeviceIds.toSet();
    final List<String> toRemove = _notifiers.keys
        .where((String k) => !keep.contains(k))
        .toList(growable: false);
    for (final String key in toRemove) {
      _notifiers.remove(key)?.dispose();
    }
    if (_notifiers.isEmpty) {
      _stopTimer();
    } else {
      _ensureTimer();
    }
  }

  void _ensureTimer() {
    if (_timer != null || _notifiers.isEmpty) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (Timer _) {
      final DateTime nowUtc = _clock().toUtc();
      for (final ValueNotifier<DateTime> notifier in _notifiers.values) {
        notifier.value = nowUtc;
      }
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void dispose() {
    _stopTimer();
    for (final ValueNotifier<DateTime> notifier in _notifiers.values) {
      notifier.dispose();
    }
    _notifiers.clear();
  }
}

final Provider<RoomTickerHub> roomTickerHubProvider = Provider<RoomTickerHub>(
  (Ref ref) {
    final RoomTickerHub hub = RoomTickerHub();
    ref.onDispose(hub.dispose);
    return hub;
  },
);

/// Helper lookup returning user display names for audit/ledger tables.
Future<Map<String, String>> loadStaffNameMap(
  AppDatabase db,
  String tenantId,
) async {
  final List<UserRow> users = await (db.select(
    db.users,
  )..where(($UsersTable t) => t.tenantId.equals(tenantId))).get();
  return <String, String>{
    for (final UserRow u in users)
      u.id: u.displayName.trim().isNotEmpty ? u.displayName.trim() : u.username,
  };
}
