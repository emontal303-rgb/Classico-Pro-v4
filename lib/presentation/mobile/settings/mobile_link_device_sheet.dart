import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:classico_pro/core/settings/staff_admin_controller.dart';
import 'package:classico_pro/core/settings/subscription_admin_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/mobile/settings/mobile_permissions_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 3-step touch-friendly Android sheet: **ربط الأجهزة والصلاحيات**
/// 1. Select existing employee (or shared device)
/// 2. Enter device serial & platform
/// 3. Open full-screen `MobilePermissionsScreen`, then save & send!
Future<void> showMobileLinkDeviceSheet(
  BuildContext context,
  WidgetRef ref, {
  String? initialEmployeeId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (BuildContext _) =>
        _MobileLinkDeviceSheet(initialEmployeeId: initialEmployeeId),
  );
}

class _MobileLinkDeviceSheet extends ConsumerStatefulWidget {
  const _MobileLinkDeviceSheet({this.initialEmployeeId});
  final String? initialEmployeeId;

  @override
  ConsumerState<_MobileLinkDeviceSheet> createState() =>
      _MobileLinkDeviceSheetState();
}

class _MobileLinkDeviceSheetState
    extends ConsumerState<_MobileLinkDeviceSheet> {
  static const String _sharedKey = '__shared__';
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _serialCtrl = TextEditingController();
  String? _selectedUserId;
  String _platform = 'android';
  String _role = 'cashier';
  Map<String, AccessLevel> _perms = RbacCatalog.cashierPreset();
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() async {
      await ref.read(staffAdminProvider.notifier).refresh();
      if (!mounted) return;
      if (widget.initialEmployeeId != null) {
        final StaffAdminVm? found = ref
            .read(staffAdminProvider)
            .staff
            .where((s) => s.id == widget.initialEmployeeId)
            .firstOrNull;
        if (found != null) _selectEmployee(found);
      }
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _serialCtrl.dispose();
    super.dispose();
  }

  void _selectEmployee(StaffAdminVm emp) {
    setState(() {
      _selectedUserId = emp.id;
      _nameCtrl.text = emp.label;
      _role = emp.role;
      _perms = Map<String, AccessLevel>.from(emp.permissions);
    });
  }

  void _selectShared() {
    setState(() {
      _selectedUserId = _sharedKey;
      _nameCtrl.clear();
      _role = 'cashier';
      _perms = RbacCatalog.cashierPreset();
    });
  }

  Future<void> _openPermissions() async {
    final String label = _nameCtrl.text.trim().isEmpty
        ? 'الجهاز الفرعي'
        : _nameCtrl.text.trim();
    final Map<String, AccessLevel>? updated = await openMobilePermissionsScreen(
      context,
      title: 'صلاحيات — $label',
      initial: _perms,
    );
    if (updated != null && mounted) setState(() => _perms = updated);
  }

  Future<void> _submit() async {
    setState(() => _sending = true);
    final String? userId =
        (_selectedUserId != null && _selectedUserId != _sharedKey)
            ? _selectedUserId
            : null;
    if (userId != null) {
      await ref
          .read(staffAdminProvider.notifier)
          .updatePermissions(userId: userId, permissions: _perms);
    }
    final String? err = await ref
        .read(subscriptionAdminProvider.notifier)
        .sendLinkRequest(
          targetSerial: _serialCtrl.text,
          employeeName: _nameCtrl.text,
          platform: _platform,
          role: _role,
          permissionsOverride: _perms,
        );
    if (!mounted) return;
    setState(() => _sending = false);
    if (err != null) {
      ref.read(toastProvider.notifier).error(err);
    } else {
      ref.read(toastProvider.notifier).success(
        'تم حفظ الصلاحيات وإرسال طلب الربط لجهاز الموظف.',
        title: 'ربط الأجهزة والصلاحيات',
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    final Color accentFg = t.isDark ? t.accent : t.accentStrong;
    final List<StaffAdminVm> staff = ref.watch(staffAdminProvider).staff;
    final bool step1Done = _selectedUserId != null;
    final int fullCnt = _perms.values.where((v) => v == AccessLevel.full).length;
    final int viewCnt = _perms.values.where((v) => v == AccessLevel.view).length;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          20,
          4,
          20,
          MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  AppIcons.build(AppIcons.devices, size: 22, color: accentFg),
                  const SizedBox(width: 8),
                  const Text(
                    'ربط الأجهزة والصلاحيات',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _selectedUserId,
                decoration: const InputDecoration(
                  labelText: '1. اختر الموظف المرتبط بالجهاز',
                ),
                items: <DropdownMenuItem<String>>[
                  for (final StaffAdminVm s in staff)
                    DropdownMenuItem<String>(
                      value: s.id,
                      child: Text('${s.label} (${s.role})'),
                    ),
                  const DropdownMenuItem<String>(
                    value: _sharedKey,
                    child: Text('جهاز عام مشترك (بدون موظف ثابت)'),
                  ),
                ],
                onChanged: (String? v) {
                  if (v == null) return;
                  if (v == _sharedKey) {
                    _selectShared();
                  } else {
                    final StaffAdminVm? emp =
                        staff.where((s) => s.id == v).firstOrNull;
                    if (emp != null) _selectEmployee(emp);
                  }
                },
              ),
              if (step1Done) ...<Widget>[
                const SizedBox(height: 12),
                if (_selectedUserId == _sharedKey) ...<Widget>[
                  TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'اسم الجهاز المشترك',
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: TextField(
                    controller: _serialCtrl,
                    decoration: const InputDecoration(
                      labelText: '2. معرف الجهاز (Serial)',
                      hintText: 'CP-AND-XXXX-XXXX-XXXX',
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _platform,
                  decoration: const InputDecoration(labelText: 'المنصة'),
                  items: const <DropdownMenuItem<String>>[
                    DropdownMenuItem(value: 'android', child: Text('أندرويد')),
                    DropdownMenuItem(value: 'windows', child: Text('ويندوز')),
                  ],
                  onChanged: (String? v) {
                    if (v != null) setState(() => _platform = v);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _role,
                  decoration: const InputDecoration(labelText: 'الدور'),
                  items: const <DropdownMenuItem<String>>[
                    DropdownMenuItem(value: 'cashier', child: Text('كاشير')),
                    DropdownMenuItem(value: 'manager', child: Text('مدير')),
                    DropdownMenuItem(value: 'waiter', child: Text('ويتر')),
                    DropdownMenuItem(value: 'viewer', child: Text('مشاهد فقط')),
                  ],
                  onChanged: (String? v) {
                    if (v != null) setState(() => _role = v);
                  },
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: _openPermissions,
                    icon: AppIcons.build(AppIcons.key, size: 18, color: accentFg),
                    label: Text('3. الصلاحيات (تحكم: $fullCnt · رؤية: $viewCnt)'),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              SizedBox(
                height: 50,
                child: FilledButton.icon(
                  onPressed: (!step1Done || _sending) ? null : _submit,
                  icon: AppIcons.build(AppIcons.check, size: 18, color: t.onAccent),
                  label: Text(_sending ? 'جارٍ الحفظ...' : 'حفظ وإرسال طلب الربط'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
