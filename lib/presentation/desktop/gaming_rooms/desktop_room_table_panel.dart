import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/gaming_rooms_controller.dart';
import 'package:classico_pro/core/operations/operations_providers.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/presentation/desktop/common/desktop_data_grid.dart';
import 'package:classico_pro/presentation/desktop/gaming_rooms/desktop_room_table_cells.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Main Desktop gaming rooms table & bottom action bar matching
/// `docs/assets/devices_reference.jpg`.
class DesktopRoomTablePanel extends ConsumerWidget {
  const DesktopRoomTablePanel({
    super.key,
    required this.state,
    required this.onSelectDevice,
    required this.onDeleteIdleDevice,
    required this.onAddPlaystation,
    required this.onAddTable,
    required this.onAddOther,
    required this.onOpenTournaments,
  });

  final GamingRoomsState state;
  final ValueChanged<String> onSelectDevice;
  final ValueChanged<GamingRoomVm> onDeleteIdleDevice;
  final VoidCallback onAddPlaystation;
  final ValueChanged<String> onAddTable;
  final VoidCallback onAddOther;
  final VoidCallback onOpenTournaments;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = AppTokens.of(context);
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);
    final RoomTickerHub tickerHub = ref.watch(roomTickerHubProvider);

    final List<({String title, AppIcon icon, List<GamingRoomVm> items})> groups =
        <({String title, AppIcon icon, List<GamingRoomVm> items})>[
          (
            title: 'بلاي ستيشن',
            icon: AppIcons.monitoringActive,
            items: state.rooms
                .where((GamingRoomVm r) => r.device.category == 'playstation')
                .toList(growable: false),
          ),
          (
            title: 'بلياردو',
            icon: AppIcons.tablePool,
            items: state.rooms
                .where((GamingRoomVm r) => r.device.category == 'billiard')
                .toList(growable: false),
          ),
          (
            title: 'تنس طاولة',
            icon: AppIcons.pingPong,
            items: state.rooms
                .where((GamingRoomVm r) => r.device.category == 'ping_pong')
                .toList(growable: false),
          ),
          (
            title: 'أجهزة أخرى',
            icon: AppIcons.house,
            items: state.rooms
                .where((GamingRoomVm r) => r.device.category == 'other')
                .toList(growable: false),
          ),
        ].where((g) => g.items.isNotEmpty).toList(growable: false);

    final List<DesktopGridRow> rows = <DesktopGridRow>[];
    for (final g in groups) {
      rows.add(
        DesktopGridRow.groupBanner(
          backgroundColor: tokens.accentSoft,
          banner: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AppIcons.build(g.icon, size: 15, color: tokens.accent),
              const SizedBox(width: 6),
              Text(
                g.title,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: tokens.accent,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 6),
              AppIcons.build(g.icon, size: 15, color: tokens.accent),
            ],
          ),
        ),
      );
      for (final GamingRoomVm room in g.items) {
        final bool selected = room.device.id == state.selectedRoom?.device.id;
        final Color rowBg = selected
            ? tokens.infoSoft
            : (room.isRunning ? tokens.surfaceElevated : tokens.surface);
        rows.add(
          DesktopGridRow(
            key: ValueKey<String>(room.device.id),
            selected: selected,
            height: ds.tableRowHeight + 6,
            backgroundColor: rowBg,
            leadingAccentColor: selected ? tokens.info : null,
            onTap: () => onSelectDevice(room.device.id),
            cells: <Widget>[
              DesktopDeviceNameCell(room: room),
              DesktopRoomStartTimeCell(room: room),
              DesktopLiveRoomTimerCell(
                room: room,
                hub: tickerHub,
                mode: RoomTimerCellMode.elapsed,
              ),
              DesktopLiveRoomTimerCell(
                room: room,
                hub: tickerHub,
                mode: RoomTimerCellMode.remaining,
              ),
              DesktopLiveRoomTimerCell(
                room: room,
                hub: tickerHub,
                mode: RoomTimerCellMode.price,
              ),
              DesktopRoomStatusCell(room: room, hub: tickerHub),
              room.isRunning
                  ? const SizedBox.shrink()
                  : IconButton(
                      tooltip: 'حذف الجهاز',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => onDeleteIdleDevice(room),
                      icon: AppIcons.build(
                        AppIcons.close,
                        size: 15,
                        color: tokens.danger,
                      ),
                    ),
            ],
          ),
        );
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(ds.cardRadius + 2),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(ds.cardRadius + 1),
              ),
              child: DesktopDataGrid(
                minWidth: 660,
                columns: const <DesktopGridColumn>[
                  DesktopGridColumn(label: 'الجهاز (Timer)', flex: 3),
                  DesktopGridColumn(label: 'البداية', flex: 2),
                  DesktopGridColumn(label: 'الوقت المنقضي', flex: 2),
                  DesktopGridColumn(label: 'المتبقي', flex: 2),
                  DesktopGridColumn(label: 'السعر', flex: 2),
                  DesktopGridColumn(label: 'الحالة', flex: 2),
                  DesktopGridColumn(label: '', fixedWidth: 42),
                ],
                rows: rows,
                emptyChild: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      AppIcons.build(
                        AppIcons.monitoringRegular,
                        size: 44,
                        color: tokens.textMuted,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'لا توجد أجهزة مضافة بعد. أضف أول جهاز بالأسفل.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 14,
              vertical: 10,
            ),
            decoration: BoxDecoration(
              color: tokens.surfaceHeader,
              borderRadius: BorderRadius.vertical(
                bottom: Radius.circular(ds.cardRadius + 1),
              ),
              border: Border(top: BorderSide(color: tokens.borderSubtle)),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: <Widget>[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: tokens.info,
                        foregroundColor: tokens.canvas,
                      ),
                      onPressed: onAddPlaystation,
                      icon: AppIcons.build(AppIcons.add, size: 16, color: tokens.canvas),
                      label: const Text('إضافة PlayStation'),
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'إضافة ترابيزة',
                      onSelected: onAddTable,
                      color: tokens.surfaceElevated,
                      itemBuilder: (BuildContext _) => const <PopupMenuEntry<String>>[
                        PopupMenuItem<String>(value: 'billiard', child: Text('بلياردو')),
                        PopupMenuItem<String>(value: 'ping_pong', child: Text('تنس طاولة')),
                      ],
                      child: Container(
                        padding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 14,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.purple,
                          borderRadius: BorderRadius.circular(ds.controlRadius),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            AppIcons.build(
                              AppIcons.add,
                              size: 16,
                              color: Theme.of(context).colorScheme.onSecondary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'إضافة ترابيزة',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onSecondary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: onAddOther,
                      icon: AppIcons.build(AppIcons.house, size: 16, color: tokens.textPrimary),
                      label: const Text('أخرى'),
                    ),
                  ],
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: tokens.warning,
                    foregroundColor: tokens.canvas,
                  ),
                  onPressed: onOpenTournaments,
                  icon: AppIcons.build(AppIcons.trophy, size: 17, color: tokens.canvas),
                  label: const Text('البطولات'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
