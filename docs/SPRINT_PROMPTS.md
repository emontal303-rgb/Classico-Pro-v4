# Classico Pro v4 — Smart Starter Prompts (1 Sprint = 1 Fresh Chat)

> Open a **fresh chat** with workspace set to **`C:\Users\Ayman\Desktop\Classico Pro`**, and paste the **single line** for the Sprint you want. Every chat automatically verifies `docs/PROGRESS.md`, stays strictly inside the Sprint boundary, runs every Exit Gate check, and updates `docs/PROGRESS.md` when finished!

---

## Sprint 0 — التجهيز وفك التعارضات
```text
اقرأ AGENTS.md و docs/PROGRESS.md و docs/MASTER_PLAN.md أولاً، ثم نفّذ Sprint 0 فقط داخل C:\Users\Ayman\Desktop\Classico Pro ولا تكتب أي شاشة أعمال. التزم ببوابات التحقق وحدّث docs/PROGRESS.md قبل الإنهاء.
```

## Sprint 1 — الأساس والأنظمة الموحدة والهوية (`Desktop` & `Mobile` منفصلان)
```text
اقرأ AGENTS.md و docs/PROGRESS.md و docs/MASTER_PLAN.md أولاً، تأكد أن Sprint 0 منتهٍ ومراجع [x]، ثم نفّذ Sprint 1 فقط مع الفصل التام بين presentation/desktop و presentation/mobile واعتماد phosphor_flutter. شغّل بوابات التحقق وحدّث docs/PROGRESS.md قبل الإنهاء.
```

## Sprint 2 — مخطط Supabase النظيف + عزل الأشجار + التراخيص (`CP1`)
```text
اقرأ AGENTS.md و docs/PROGRESS.md و docs/MASTER_PLAN.md أولاً، تأكد أن Sprint 1 منتهٍ ومراجع [x]، ثم نفّذ Sprint 2 فقط (بدون لمس supabase_mcp الخاص بـ CountMarble!). شغّل فحوصات الأمان و SonarQube gate وحدّث docs/PROGRESS.md قبل الإنهاء.
```

## Sprint 3 — النواة المحاسبية والمخزون بالجرام والترحيل
```text
اقرأ AGENTS.md و docs/PROGRESS.md و docs/MASTER_PLAN.md و docs/FEATURE_AUDIT_V3.md (القسم 12) أولاً، تأكد أن Sprint 2 منتهٍ ومراجع [x]، ثم نفّذ Sprint 3 فقط باستخدام مهارة accounting-logic-guard واختبارات flutter test كاملة. حدّث docs/PROGRESS.md قبل الإنهاء.
```

## Sprint 4 — طابور المزامنة الحديث + النسخ المضغوطة + الكاش
```text
اقرأ AGENTS.md و docs/PROGRESS.md و docs/MASTER_PLAN.md أولاً، تأكد أن Sprint 3 منتهٍ ومراجع [x]، ثم نفّذ Sprint 4 فقط شاملاً اختبار Cross-Tree Isolation و SonarQube gate. حدّث docs/PROGRESS.md قبل الإنهاء.
```

## Sprint 5 — الشاشات التشغيلية اليومية (`Desktop` + `Mobile`)
```text
اقرأ AGENTS.md و docs/PROGRESS.md و docs/MASTER_PLAN.md و docs/FEATURE_AUDIT_V3.md (الأقسام 1–4 و6 و12) أولاً، تأكد أن Sprint 4 منتهٍ ومراجع [x]، ثم نفّذ Sprint 5 فقط بتصميم منفصل لـ Windows و Android ومطابقة الصورة docs/assets/devices_reference.jpg. حدّث docs/PROGRESS.md قبل الإنهاء.
```

## Sprint 6 — لوحة الإدارة (9 تبويبات) + التقارير + الأرشيف (7 تبويبات)
```text
اقرأ AGENTS.md و docs/PROGRESS.md و docs/MASTER_PLAN.md و docs/FEATURE_AUDIT_V3.md (الأقسام 5 و8 و10 و11) أولاً، تأكد أن Sprint 5 منتهٍ ومراجع [x]، ثم نفّذ Sprint 6 فقط واختبر الأداء على 10,000 فاتورة. حدّث docs/PROGRESS.md قبل الإنهاء.
```

## Sprint 7 — البطولات + البوابة العامة + فحص الأذرع
```text
اقرأ AGENTS.md و docs/PROGRESS.md و docs/MASTER_PLAN.md و docs/FEATURE_AUDIT_V3.md (الأقسام 7 و9 و14 و15) أولاً، تأكد أن Sprint 6 منتهٍ ومراجع [x]، ثم نفّذ Sprint 7 فقط مع إصلاح كل الأخطاء الـ 21 في البطولات والبوابة العامة وقراءات الأذرع الحقيقية. حدّث docs/PROGRESS.md قبل الإنهاء.
```

## Sprint 8 — التحديثات السريعة + CI/CD + التنظيف النهائي
```text
اقرأ AGENTS.md و docs/PROGRESS.md و docs/MASTER_PLAN.md أولاً، تأكد أن Sprint 7 منتهٍ ومراجع [x]، ثم نفّذ Sprint 8 فقط مع SonarQube النهائي و flutter_a11y_agent و desloppify و Golden tests. حدّث docs/PROGRESS.md قبل الإنهاء.
```

## Sprint 9 — الترحيل الآمن من القديم والإطلاق الرسمي
```text
اقرأ AGENTS.md و docs/PROGRESS.md و docs/MASTER_PLAN.md (القسم 9) أولاً، تأكد أن Sprint 8 منتهٍ ومراجع [x]، ثم نفّذ Sprint 9 فقط مع التصدير الكامل أولاً والمطابقة المالية 0.00 ج قبل أي حذف للمشروع القديم. حدّث docs/PROGRESS.md قبل الإنهاء.
```

---

## Recovery / Audit Prompt (لو توقف شات أو شككت في أي خطأ)
```text
اقرأ AGENTS.md و docs/PROGRESS.md وراجع حالة آخر Sprint فقط دون تعديل ملفات أخرى: شغّل flutter analyze و flutter test و dart run tool/check_line_limits.dart، وأبلغني بأي نقص أو مخالفة للقواعد أو خطوة متبقية قبل الانتقال للسبرنت التالي.
```
