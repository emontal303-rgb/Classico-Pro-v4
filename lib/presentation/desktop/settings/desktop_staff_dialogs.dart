import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:classico_pro/core/settings/staff_admin_controller.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> showDesktopStaffEditorDialog(
  BuildContext context,
  WidgetRef ref,
  StaffAdminVm? existing,
) async {
  final TextEditingController userCtrl = TextEditingController(
    text: existing?.username ?? '',
  );
  final TextEditingController nameCtrl = TextEditingController(
    text: existing?.displayName ?? '',
  );
  final TextEditingController pwCtrl = TextEditingController();
  final TextEditingController pinCtrl = TextEditingController();
  final TextEditingController salaryCtrl = TextEditingController(
    text: existing == null
        ? '0.00'
        : (existing.baseSalaryPiasters / 100).toStringAsFixed(2),
  );
  String role = existing?.role ?? 'cashier';
  String cycle = existing?.salaryCycle ?? 'monthly';

  final bool? saved = await showDialog<bool>(
    context: context,
    builder: (BuildContext ctx) => StatefulBuilder(
      builder: (BuildContext ctx, StateSetter setLocal) => AlertDialog(
        title: Text(existing == null ? 'إضافة موظف جديد' : 'تعديل موظف'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextField(
                  controller: userCtrl,
                  enabled: existing?.isProtectedAdmin != true,
                  decoration: const InputDecoration(
                    labelText: 'اسم المستخدم (دخول)',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'الاسم المعروض',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: pwCtrl,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: existing == null
                        ? 'كلمة المرور (تُشفّر بـ PBKDF2)'
                        : 'كلمة مرور جديدة (اتركها فارغة للإبقاء)',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: pinCtrl,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'رمز PIN السريع (4-6 أرقام اختياري)',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: salaryCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'الراتب الأساسي (ج.م)',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: cycle,
                        decoration: const InputDecoration(
                          labelText: 'دورة الراتب',
                          isDense: true,
                        ),
                        items: const <DropdownMenuItem<String>>[
                          DropdownMenuItem(value: 'monthly', child: Text('شهري')),
                          DropdownMenuItem(value: 'weekly', child: Text('أسبوعي')),
                        ],
                        onChanged: (String? v) =>
                            setLocal(() => cycle = v ?? 'monthly'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: role,
                  decoration: const InputDecoration(
                    labelText: 'صلاحية الدخول',
                    isDense: true,
                  ),
                  items: const <DropdownMenuItem<String>>[
                    DropdownMenuItem(value: 'admin', child: Text('مدير')),
                    DropdownMenuItem(value: 'manager', child: Text('مشرف')),
                    DropdownMenuItem(value: 'cashier', child: Text('كاشير')),
                    DropdownMenuItem(value: 'waiter', child: Text('ويتر')),
                  ],
                  onChanged: existing?.isProtectedAdmin == true
                      ? null
                      : (String? v) => setLocal(() => role = v ?? 'cashier'),
                ),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('حفظ')),
        ],
      ),
    ),
  );

  if (saved == true) {
    int salaryPiasters = 0;
    try {
      salaryPiasters = Money.parseEgp(
        salaryCtrl.text.trim().isEmpty ? '0' : salaryCtrl.text.trim(),
      ).piasters;
    } on Exception {
      ref.read(toastProvider.notifier).error('قيمة الراتب غير صالحة.');
      userCtrl.dispose();
      nameCtrl.dispose();
      pwCtrl.dispose();
      pinCtrl.dispose();
      salaryCtrl.dispose();
      return;
    }
    final String? err = await ref.read(staffAdminProvider.notifier).saveStaff(
      existingId: existing?.id,
      username: userCtrl.text,
      displayName: nameCtrl.text,
      newPassword: pwCtrl.text.isEmpty ? null : pwCtrl.text,
      newPin: pinCtrl.text.isEmpty ? null : pinCtrl.text,
      baseSalaryPiasters: salaryPiasters,
      salaryCycle: cycle,
      role: role,
    );
    if (err != null) {
      ref.read(toastProvider.notifier).error(err);
    } else {
      ref.read(toastProvider.notifier).success('تم حفظ بيانات الموظف.');
    }
  }
  userCtrl.dispose();
  nameCtrl.dispose();
  pwCtrl.dispose();
  pinCtrl.dispose();
  salaryCtrl.dispose();
}

Future<void> showDesktopStaffPermissionsDialog(
  BuildContext context,
  WidgetRef ref,
  StaffAdminVm emp,
) async {
  Map<String, AccessLevel> working = Map<String, AccessLevel>.from(emp.permissions);
  final bool? saved = await showDialog<bool>(
    context: context,
    builder: (BuildContext ctx) => StatefulBuilder(
      builder: (BuildContext ctx, StateSetter setLocal) => AlertDialog(
        title: Text('تخصيص صلاحيات — ${emp.label}'),
        content: SizedBox(
          width: 540,
          height: 460,
          child: ListView(
            children: RbacCatalog.modules.map((RbacModuleDef m) {
              return Padding(
                padding: EdgeInsetsDirectional.only(
                  start: m.parentKey != null ? 24 : 0,
                  bottom: 6,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        m.label,
                        style: TextStyle(
                          fontWeight: m.parentKey == null
                              ? FontWeight.w800
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                    SegmentedButton<AccessLevel>(
                      showSelectedIcon: false,
                      segments: const <ButtonSegment<AccessLevel>>[
                        ButtonSegment(value: AccessLevel.hidden, label: Text('مخفي')),
                        ButtonSegment(value: AccessLevel.view, label: Text('رؤية')),
                        ButtonSegment(value: AccessLevel.full, label: Text('تحكم')),
                      ],
                      selected: <AccessLevel>{working[m.key] ?? AccessLevel.hidden},
                      onSelectionChanged: (Set<AccessLevel> s) {
                        setLocal(() {
                          working = RbacCatalog.applyCascade(
                            working,
                            m.key,
                            s.first,
                          );
                        });
                      },
                    ),
                  ],
                ),
              );
            }).toList(growable: false),
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('حفظ الصلاحيات')),
        ],
      ),
    ),
  );
  if (saved != true) return;
  final String? err = await ref
      .read(staffAdminProvider.notifier)
      .updatePermissions(userId: emp.id, permissions: working);
  if (err != null) {
    ref.read(toastProvider.notifier).error(err);
  } else {
    ref.read(toastProvider.notifier).success('تم تحديث الصلاحيات بنجاح.');
  }
}
