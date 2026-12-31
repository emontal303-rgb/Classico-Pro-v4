import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:classico_pro/core/settings/staff_admin_controller.dart';
import 'package:classico_pro/core/settings/subscription_admin_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/settings/desktop_staff_permissions_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 3-step Desktop wizard: **ربط الأجهزة والصلاحيات**
/// 1. Select an existing employee (or shared device)
/// 2. Enter device serial & platform
/// 3. Review/edit permissions in the full professional RBAC dialog, then save & send!
Future<void> showDesktopLinkDeviceDialog(
  BuildContext context,
  WidgetRef ref, {
  String? initialEmployeeId,
}) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext _) =>
        _DesktopLinkDeviceDialog(initialEmployeeId: initialEmployeeId),
  );
}

class _DesktopLinkDeviceDialog extends ConsumerStatefulWidget {
  const _DesktopLinkDeviceDialog({this.initialEmployeeId});
  final String? initialEmployeeId;

  @override
  ConsumerState<_DesktopLinkDeviceDialog> createState() =>
      _DesktopLinkDeviceDialogState();
}

class _DesktopLinkDeviceDialogState
    extends ConsumerState<_DesktopLinkDeviceDialog> {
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
      final List<StaffAdminVm> staff = ref.read(staffAdminProvider).staff;
      if (widget.initialEmployeeId != null) {
        final StaffAdminVm? found = staff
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

  Future<void> _openFullPermissions() async {
    final String label = _nameCtrl.text.trim().isEmpty
        ? 'الجهاز الفرعي'
        : _nameCtrl.text.trim();
    final Map<String, AccessLevel>? updated =
        await showDesktopPermissionsPickerDialog(
          context,
          title: 'صلاحيات الربط — $label',
          initial: _perms,
        );
    if (updated != null && mounted) {
      setState(() => _perms = updated);
    }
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
        'تم حفظ الصلاحيات وإرسال طلب الربط إلى جهاز الموظف.',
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

    return AlertDialog(
      titlePadding: const EdgeInsetsDirectional.fromSTEB(24, 22, 24, 12),
      contentPadding: const EdgeInsetsDirectional.fromSTEB(24, 8, 24, 18),
      title: Row(
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: t.accentSoft,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Center(
              child: AppIcons.build(AppIcons.devices, size: 21, color: accentFg),
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(child: Text('ربط الأجهزة والصلاحيات')),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _StepHeader('1', 'اختيار الموظف أو نوع الجهاز', done: step1Done),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _selectedUserId,
                decoration: const InputDecoration(
                  labelText: 'اختر الموظف المرتبط بالجهاز',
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
                const SizedBox(height: 16),
                const _StepHeader('2', 'بيانات الجهاز الفرعي', done: false),
                const SizedBox(height: 8),
                if (_selectedUserId == _sharedKey) ...<Widget>[
                  TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'اسم الجهاز المشترك',
                      hintText: 'مثال: كاشير الصالة الرئيسي',
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: TextField(
                    controller: _serialCtrl,
                    decoration: const InputDecoration(
                      labelText: 'معرف الجهاز (Serial)',
                      hintText: 'CP-AND-XXXX-XXXX-XXXX',
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: DropdownButtonFormField<String>(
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
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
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
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const _StepHeader('3', 'الصلاحيات المطبّقة على الموظف والجهاز', done: false),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsetsDirectional.all(12),
                  decoration: BoxDecoration(
                    color: t.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: t.borderSubtle),
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'تحكم كامل: $fullCnt · رؤية فقط: $viewCnt',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: _openFullPermissions,
                        icon: AppIcons.build(AppIcons.key, size: 16, color: accentFg),
                        label: const Text('فتح نافذة الصلاحيات'),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton.icon(
          onPressed: (!step1Done || _sending) ? null : _submit,
          icon: AppIcons.build(AppIcons.check, size: 16, color: t.onAccent),
          label: Text(_sending ? 'جارٍ الحفظ...' : 'حفظ وإرسال طلب الربط'),
        ),
      ],
    );
  }
}

class _StepHeader extends StatelessWidget {
  const _StepHeader(this.number, this.title, {required this.done});
  final String number;
  final String title;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    final Color color = done ? t.success : (t.isDark ? t.accent : t.accentStrong);
    return Row(
      children: <Widget>[
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.16),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(
            number,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: t.textPrimary),
        ),
      ],
    );
  }
}
