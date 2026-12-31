import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/settings/staff_admin_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

export 'package:classico_pro/presentation/desktop/settings/desktop_staff_permissions_dialog.dart';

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
        titlePadding: const EdgeInsetsDirectional.fromSTEB(24, 22, 24, 12),
        contentPadding: const EdgeInsetsDirectional.fromSTEB(24, 8, 24, 18),
        title: Row(
          children: <Widget>[
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppTokens.of(ctx).accentSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: AppIcons.build(
                  AppIcons.userPlus,
                  size: 20,
                  color: AppTokens.of(ctx).isDark
                      ? AppTokens.of(ctx).accent
                      : AppTokens.of(ctx).accentStrong,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(existing == null ? 'إضافة موظف جديد' : 'تعديل موظف'),
            ),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const SizedBox(height: 4),
                TextField(
                  controller: userCtrl,
                  enabled: existing?.isProtectedAdmin != true,
                  decoration: const InputDecoration(
                    labelText: 'اسم المستخدم (دخول)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'الاسم المعروض',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: pwCtrl,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: existing == null
                        ? 'كلمة المرور (تُشفّر بـ PBKDF2)'
                        : 'كلمة مرور جديدة (اتركها فارغة للإبقاء)',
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
