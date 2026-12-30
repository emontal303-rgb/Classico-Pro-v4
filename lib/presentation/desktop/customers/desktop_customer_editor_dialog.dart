import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/operations/customers_controller.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> showDesktopCustomerEditorDialog(
  BuildContext context,
  WidgetRef ref, {
  CustomerRow? existing,
}) async {
  final TextEditingController nameCtrl = TextEditingController(
    text: existing?.name ?? '',
  );
  final TextEditingController phoneCtrl = TextEditingController(
    text: existing?.phone ?? '',
  );
  final TextEditingController limitCtrl = TextEditingController(
    text: existing == null || existing.creditLimitPiasters == 0
        ? '0'
        : Money.fromPiasters(
            existing.creditLimitPiasters,
          ).formatEgp(withCurrency: false),
  );
  final TextEditingController notesCtrl = TextEditingController(
    text: existing?.notes ?? '',
  );

  await showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => AlertDialog(
      title: Text(existing == null ? 'إضافة عميل جديد' : 'تعديل بيانات العميل'),
      content: SizedBox(
        width: 390,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'اسم العميل'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: phoneCtrl,
              textDirection: TextDirection.ltr,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'رقم الهاتف / واتساب'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: limitCtrl,
              textDirection: TextDirection.ltr,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'الحد الائتماني (ج) — 0 لغير محدود',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: notesCtrl,
              decoration: const InputDecoration(labelText: 'ملاحظات'),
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
              final int limit = limitCtrl.text.trim().isEmpty
                  ? 0
                  : Money.parseEgp(limitCtrl.text).piasters;
              await ref.read(customersProvider.notifier).saveCustomer(
                existingId: existing?.id,
                name: nameCtrl.text,
                phone: phoneCtrl.text,
                creditLimitPiasters: limit,
                notes: notesCtrl.text,
              );
              if (ctx.mounted) Navigator.of(ctx).pop();
            } on Exception catch (e) {
              ref.read(toastProvider.notifier).error('$e');
            }
          },
          child: const Text('حفظ'),
        ),
      ],
    ),
  );
  nameCtrl.dispose();
  phoneCtrl.dispose();
  limitCtrl.dispose();
  notesCtrl.dispose();
}
