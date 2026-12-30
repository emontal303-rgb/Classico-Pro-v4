import 'dart:async';

import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/operations/gaming_rooms_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/transfers/transfer_models.dart';
import 'package:classico_pro/core/ui_services/queued_dialog_service.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/gaming_rooms/desktop_room_dialogs.dart';
import 'package:classico_pro/presentation/desktop/gaming_rooms/desktop_room_side_panel.dart';
import 'package:classico_pro/presentation/desktop/gaming_rooms/desktop_room_table_panel.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:classico_pro/presentation/desktop/tournaments/desktop_tournaments_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Windows Desktop Gaming Rooms Command Center matching
/// `docs/assets/devices_reference.jpg`:
/// - Right (RTL start): grouped devices `DataTable2` + bottom action bar
/// - Left (RTL end): `إعدادات الجهاز` (with pricing dropdown above `سعر الساعة`)
///   + `ركن الطلبات`.
class DesktopGamingRoomsView extends ConsumerStatefulWidget {
  const DesktopGamingRoomsView({super.key});

  @override
  ConsumerState<DesktopGamingRoomsView> createState() =>
      _DesktopGamingRoomsViewState();
}

class _DesktopGamingRoomsViewState
    extends ConsumerState<DesktopGamingRoomsView> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() => ref.read(gamingRoomsProvider.notifier).refresh());
  }

  Future<void> _addAuto(String category) async {
    final GamingRoomsController ctrl = ref.read(gamingRoomsProvider.notifier);
    final String name = await ctrl.nextAutoName(category);
    try {
      await ctrl.addDevice(name: name, category: category);
      if (mounted) {
        ref.read(toastProvider.notifier).success('تمت إضافة $name');
      }
    } on Exception catch (e) {
      if (mounted) ref.read(toastProvider.notifier).error('$e');
    }
  }

  Future<void> _addOtherPrompt() async {
    final GamingRoomsState st = ref.read(gamingRoomsProvider);
    final String? name = await ref.read(queuedDialogProvider.notifier).showPrompt(
      title: 'إضافة جهاز أو غرفة أخرى',
      message: 'اختر اسماً من المقترحات أو اكتب اسماً جديداً:',
      hintText: 'مثال: VIP Room',
      suggestions: st.existingNames,
      validator: (String v) =>
          v.trim().isEmpty ? 'الاسم مطلوب' : null,
    );
    if (name == null || !mounted) return;
    try {
      await ref.read(gamingRoomsProvider.notifier).addDevice(
        name: name,
        category: 'other',
      );
      if (mounted) ref.read(toastProvider.notifier).success('تمت إضافة $name');
    } on Exception catch (e) {
      if (mounted) ref.read(toastProvider.notifier).error('$e');
    }
  }

  Future<void> _deleteIdle(GamingRoomVm room) async {
    final bool ok = await ref.read(queuedDialogProvider.notifier).showConfirm(
      title: 'حذف الجهاز',
      message: 'هل تريد إزالة "${room.device.name}" من الشاشة؟',
      tone: DialogTone.danger,
      confirmLabel: 'حذف',
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(gamingRoomsProvider.notifier).deleteIdleDevice(room.device.id);
    } on Exception catch (e) {
      if (mounted) ref.read(toastProvider.notifier).error('$e');
    }
  }

  Future<void> _openTransferToRoom(GamingRoomVm room) async {
    final List<GamingRoomVm> idle = ref.read(gamingRoomsProvider).idleRooms;
    if (idle.isEmpty) {
      ref.read(toastProvider.notifier).warning('لا توجد أجهزة متاحة حالياً للنقل.');
      return;
    }
    String targetId = idle.first.device.id;
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext _, StateSetter setLocal) => AlertDialog(
          title: Text('نقل جلسة ${room.device.name} إلى جهاز آخر'),
          content: DropdownButtonFormField<String>(
            initialValue: targetId,
            decoration: const InputDecoration(labelText: 'الجهاز الهدف'),
            items: idle
                .map(
                  (GamingRoomVm r) => DropdownMenuItem<String>(
                    value: r.device.id,
                    child: Text(r.device.name),
                  ),
                )
                .toList(growable: false),
            onChanged: (String? v) {
              if (v != null) setLocal(() => targetId = v);
            },
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  await ref.read(gamingRoomsProvider.notifier).transferToDevice(
                    sourceSessionId: room.runningSession!.id,
                    targetDeviceId: targetId,
                  );
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  if (mounted) {
                    ref.read(toastProvider.notifier).success('تم نقل الجلسة بنجاح.');
                  }
                } on Exception catch (e) {
                  if (mounted) ref.read(toastProvider.notifier).error('$e');
                }
              },
              child: const Text('نقل الجلسة'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openTransferToLounge(GamingRoomVm room) async {
    final List<LoungeInvoiceRow> open =
        ref.read(gamingRoomsProvider).openLoungeInvoices;
    RoomToLoungeMode mode = RoomToLoungeMode.fullSessionClose;
    String? targetInvoiceId;
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext _, StateSetter setLocal) => AlertDialog(
          title: Text('ترحيل ${room.device.name} إلى الصالة'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                SegmentedButton<RoomToLoungeMode>(
                  segments: const <ButtonSegment<RoomToLoungeMode>>[
                    ButtonSegment<RoomToLoungeMode>(
                      value: RoomToLoungeMode.fullSessionClose,
                      label: Text('إيقاف وترحيل كامل'),
                    ),
                    ButtonSegment<RoomToLoungeMode>(
                      value: RoomToLoungeMode.ordersOnly,
                      label: Text('الطلبات فقط'),
                    ),
                  ],
                  selected: <RoomToLoungeMode>{mode},
                  onSelectionChanged: (Set<RoomToLoungeMode> s) =>
                      setLocal(() => mode = s.first),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue: targetInvoiceId,
                  decoration: const InputDecoration(
                    labelText: 'فاتورة الصالة الهدف',
                  ),
                  items: <DropdownMenuItem<String?>>[
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('فتح فاتورة صالة جديدة تلقائياً'),
                    ),
                    ...open.map(
                      (LoungeInvoiceRow inv) => DropdownMenuItem<String?>(
                        value: inv.id,
                        child: Text(inv.tableLabel),
                      ),
                    ),
                  ],
                  onChanged: (String? v) => setLocal(() => targetInvoiceId = v),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  await ref.read(gamingRoomsProvider.notifier).transferToLounge(
                    sourceSessionId: room.runningSession!.id,
                    targetLoungeInvoiceId: targetInvoiceId,
                    newTableLabel: targetInvoiceId == null
                        ? 'ترحيل ${room.device.name}'
                        : null,
                    mode: mode,
                  );
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  if (mounted) {
                    ref.read(toastProvider.notifier).success('تم الترحيل للصالة بنجاح.');
                  }
                } on Exception catch (e) {
                  if (mounted) ref.read(toastProvider.notifier).error('$e');
                }
              },
              child: const Text('تأكيد الترحيل'),
            ),
          ],
        ),
      ),
    );
  }

  void _showAllOrdersDialog(GamingRoomVm room) {
    final AppTokens tokens = AppTokens.of(context);
    unawaited(
      showDialog<void>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: Text('ملخص طلبات ${room.device.name}'),
          content: SizedBox(
            width: 380,
            child: room.orders.isEmpty
                ? const Text('لا توجد طلبات مسجلة.')
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: room.orders
                        .map(
                          (SessionOrderRow o) => ListTile(
                            dense: true,
                            title: Text(o.itemNameSnapshot),
                            subtitle: Text('الكمية: ${o.qty}'),
                            trailing: Text(
                              Money.fromPiasters(o.totalPiasters).formatEgp(),
                              style: TextStyle(
                                color: tokens.accent,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        )
                        .toList(growable: false),
                  ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إغلاق'),
            ),
          ],
        ),
      ),
    );
  }

  void _showTournamentsRoadmapNotice() {
    unawaited(
      showDialog<void>(
        context: context,
        builder: (BuildContext _) => const DesktopTournamentsDialog(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);
    final GamingRoomsState st = ref.watch(gamingRoomsProvider);
    final GamingRoomVm? selected = st.selectedRoom;

    return Padding(
      padding: EdgeInsetsDirectional.all(ds.panelPadding),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // RTL start (right side): main table matching devices_reference.jpg
          Expanded(
            child: DesktopRoomTablePanel(
              state: st,
              onSelectDevice: (String id) =>
                  ref.read(gamingRoomsProvider.notifier).selectDevice(id),
              onDeleteIdleDevice: (GamingRoomVm r) => unawaited(_deleteIdle(r)),
              onAddPlaystation: () => unawaited(_addAuto('playstation')),
              onAddTable: (String cat) => unawaited(_addAuto(cat)),
              onAddOther: () => unawaited(_addOtherPrompt()),
              onOpenTournaments: _showTournamentsRoadmapNotice,
            ),
          ),
          SizedBox(width: ds.sectionGap),
          // RTL end (left side): settings & orders side panel
          DesktopRoomSidePanel(
            room: selected,
            pricingTypes: st.pricingTypes,
            menuItems: st.menuItems,
            onStartSession: (String? ptId, int rate, int prepaidMin) async {
              if (selected == null) return;
              try {
                await ref.read(gamingRoomsProvider.notifier).startSession(
                  deviceId: selected.device.id,
                  pricingTypeId: ptId,
                  hourlyRatePiasters: rate,
                  prepaidMinutes: prepaidMin,
                );
              } on Exception catch (e) {
                if (mounted) ref.read(toastProvider.notifier).error('$e');
              }
            },
            onStopAndCheckout: () {
              if (selected?.runningSession == null) return;
              unawaited(
                showDialog<void>(
                  context: context,
                  builder: (BuildContext _) => DesktopRoomCheckoutDialog(
                    room: selected!,
                    customers: st.customers,
                    onSettled: () {},
                  ),
                ),
              );
            },
            onOpenTransferToRoom: () {
              if (selected?.runningSession != null) {
                unawaited(_openTransferToRoom(selected!));
              }
            },
            onOpenTransferToLounge: () {
              if (selected?.runningSession != null) {
                unawaited(_openTransferToLounge(selected!));
              }
            },
            onAddOrder: (MenuItemRow item, int qty) async {
              final SessionRow? s = selected?.runningSession;
              if (s == null) return;
              try {
                await ref.read(gamingRoomsProvider.notifier).addOrder(
                  sessionId: s.id,
                  menuItem: item,
                  qty: qty,
                );
              } on Exception catch (e) {
                if (mounted) ref.read(toastProvider.notifier).error('$e');
              }
            },
            onRemoveOrder: (SessionOrderRow o) async {
              final SessionRow? s = selected?.runningSession;
              if (s == null) return;
              await ref.read(gamingRoomsProvider.notifier).removeOrder(
                sessionId: s.id,
                orderId: o.id,
              );
            },
            onShowAllOrders: () {
              if (selected != null) _showAllOrdersDialog(selected);
            },
          ),
        ],
      ),
    );
  }
}
