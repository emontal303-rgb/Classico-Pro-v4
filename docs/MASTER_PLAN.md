# الخطة الهندسية والمعمارية الشاملة — **Classico Pro v4**
> تصنيف النظام: **`Vertical POS + Light ERP`** *(70% سرعة تشغيل كافيه وغرف بلايستيشن + 25% نواة محاسبية ومخزنية بالجرام + 5% إدارة عملاء آجل وولاء مستقبلاً)*
> المسار المستهدف: `C:\Users\Ayman\Desktop\Classico Pro` (مجلد جديد فارغ جاهز للتهيئة)
> المرجع الوظيفي: `Classico app` (Vue 3 + Electron + Node `server.js`)
> المرجع الهندسي ونظام التراخيص: فلسفة `Count Marble` (Flutter Commercial ERP + Ed25519 Keygen) — **مع فصل تام ومستقل 100% في الكود وحساب Supabase والمفاتيح**
> قاعدة البيانات السحابية المستهدفة: **مشروع Supabase جديد كلياً ونظيف ("على نظافة") على حساب Classico المنفصل** يُنشأ بعد الانتهاء من البناء، مع تصدير واستيراد كامل بيانات المستخدمين الحاليين قبل حذف المشروع القديم (`qhlxmdbvvqelgbyzpugt`)

---

## 1. قرار المنظومة البرمجية (Tech Stack Decision)

### مقارنة الخيارات الثلاثة الأقوى عالمياً لبرامج نقاط البيع والكافيهات

| المعيار | **Flutter + Drift + Supabase** *(موصى به بقوة)* | Electron + Vue + Capacitor | Tauri (Rust) + Vue + Capacitor |
| :--- | :--- | :--- | :--- |
| **نواة واحدة لـ `.exe` و `.apk`** | ✅ **حقيقية 100% (Native AOT)** | ⚠️ ويب داخل WebView ثقيل على أندرويد | ⚠️ واجهة ويب + Rust غير مُهيأ على جهازك |
| **استهلاك الرامات (Windows)** | ✅ **~60–140 MB** | ❌ 250–600+ MB (Chromium + Node) | ✅ ~40–90 MB |
| **سرعة التشغيل والاستجابة أوفلاين** | ✅ فورية (< 1 ثانية) عبر SQLite FFI | ⚠️ بطء في الإقلاع وتشغيل `server.js` | ✅ سريعة |
| **تطابق مع منظومة `Count Marble`** | ✅ **مطابق 100%** (نفس الخبرة والبنية ونظام المفاتيح) | ❌ يفرض إعادة بناء نظام التراخيص | ❌ لغة Rust جديدة وغير مثبتة |
| **جاهزية الأدوات على جهازك حالياً** | ✅ Flutter 3.47.9 + Dart 3.13.7 + Android SDK + JDK 17 + MSVC | ✅ Node فقط | ❌ `rustc`/`cargo` غير مثبتين |
| **تصميم منفصل للكمبيوتر والموبايل** | ✅ `desktop/` و `mobile/` من نفس النواة | ⚠️ CSS responsive فقط | ⚠️ CSS responsive فقط |
| **حماية الكود التجاري** | ✅ `--obfuscate` + AOT Machine Code | ❌ JS سهل الفك والنسخ | ⚠️ Rust محمي + JS مكشوف |

> [!IMPORTANT]
> **القرار النهائي:** بناء **Classico Pro** بـ **Flutter 3.47+ (Dart 3.13+)** بنواة واحدة تُخرج:
> 1. **`Windows .exe`** (تطبيق سطح مكتب أصلي + مثبت Inno Setup احترافي)
> 2. **`Android .apk`** (تطبيق أندرويد حقيقي وسريع للكاشير والويتر والمالك)
> 3. **رابط التسجيل العام للبطولات (`/tournaments/register`)**: **كما هو عليه الوضع الحالي تماماً** (صفحة ويب خفيفة **Vue 3 + Vite** منشورة على **GitHub Pages** داخل مجلد `public_tournament_web/`) وتخاطب نفس دوال RPC النظيفة والآمنة في مشروع Supabase الجديد حتى تفتح مع اللاعبين فوراً من باقة الهاتف.

---

## 2. أفضل الحزم والأدوات عالمياً (الأعلى تقييماً على pub.dev)

### Core & Architecture
| الدور | الحزمة / الأداة | سبب الاختيار |
| :--- | :--- | :--- |
| إدارة الحالة | `flutter_riverpod` (v3.x) | أسرع وأكثر أماناً، مع `autoDispose` لتحرير الرامات تلقائياً |
| التوجيه والمسارات | `go_router` | حماية المسارات (Auth + License + RBAC Guards) وتوجيه Deep-Links |
| قاعدة البيانات المحلية | **`drift` + `sqlite3_flutter_libs`** *(ترقية عن `sqflite`)* | **أفضل خيار offline-first**: استعلامات Type-Safe في وقت الترجمة + **Reactive Streams** + Migrations آمنة + يعمل محلياً على Windows & Android بنفس الكود |
| السحابة | `supabase_flutter` | Realtime + Auth + RPC + Storage + Edge Functions |
| التشفير والمفاتيح | `cryptography` + `crypto` + `flutter_secure_storage` | التحقق من توقيع **Ed25519** محلياً وحفظ التوكنات في Windows DPAPI / Android Keystore |
| معرّف الجهاز والشبكة | `device_info_plus` + `connectivity_plus` + `uuid` | توليد Serial Hardware ثابت ومراقبة جودة الاتصال الحقيقية |
| واجهة سطح المكتب | `window_manager` | التحكم الكامل في النافذة، الشريط العلوي، Fullscreen، وتقفل النسخة المكررة (Single Instance) |

### الطباعة، التقارير، فحص الأذرع، والرسوم
| الدور | الحزمة / الأداة | سبب الاختيار |
| :--- | :--- | :--- |
| طباعة حرارية عربي RTL (58mm/80mm) | **`esc_pos_utils_plus` مع Rasterizer خاص بنا + `pdf`/`printing`** | **حل جذري لمشكلة تقطّع الحروف العربية** في الطابعات الحرارية بدون تكديس حزم متضاربة — تحويل الإيصال العربي لصورة أحادية اللون وإرسالها عبر USB/Bluetooth/LAN |
| فواتير وتقارير PDF | `pdf` + `printing` + خط `Cairo` محلي | طباعة أبيض/أسود حادة وعالية التباين + تقارير تتويج البطولات |
| تصدير Excel | `excel` | تصدير كشوف الحسابات والأرشيف والجرد |
| الرسوم البيانية والتحليلات | `fl_chart` | تحليلات الأرباح والذروة والأكثر مبيعاً (بدون أي اعتماد على إنترنت/CDN) |
| **فحص الأذرع (Gamepad Diagnostic)** | **`gamepads`** *(Windows + Android)* + **`win32_gamepad`** *(Windows XInput إضافي)* | كشف الأذرع المتعددة، قراءة الأزرار والمحاور، قياس **Stick Drift** مع Deadzone، اختبار **Rumble/Vibration**، وحساب Polling Rate (Hz) |
| تحديث التطبيق التلقائي | GitHub Releases API + `package_info_plus` + `open_filex` | فحص الإصدارات الجديدة وتثبيتها مباشرة (بديل أخف من `electron-updater`) |
| توليد QR للبطولات | `qr_flutter` | مشاركة رابط التسجيل العام للبطولة مباشرة (أوفلاين بالكامل!) |
| ضغط الصور | **`image` (داخل `Isolate.run`)** *(+ `flutter_image_compress` على Android فقط إن لزم WebP أصلي)* | ضغط شعارات الصالة وصور البطولات قبل رفعها (بدون تعارض على Windows) |
| **أيقونات فخمة وموحدة** | **`phosphor_flutter` (`Duotone` / `Fill` / `Regular` — `MIT`) + `flutter_svg`** | 6 أوزان في عائلة واحدة مجانية تجارياً (غير نشط = `Regular`، نشط = `Duotone`/`Fill`!) + عرض الـ 64 شعار بطولة وأيقونات `PS4/PS5`/الكافيه SVG أوفلاين |
| **جداول Desktop الكثيفة** | **`data_table_2`** *(في `desktop/` فقط)* | رؤوس مثبتة، فرز، وتمرير سلس لجداول الغرف والأرشيف والتقارير على ويندوز |
| **حركات خفيفة وراقية** | **`flutter_animate`** *(بدون Lottie ثقيلة!)* | انتقالات `180–220ms` ونبض تنبيه `< 5 دقائق` بوزن ورام شبه صفر |
| **أيقونة التطبيق وSplash الأصلي** | **`flutter_launcher_icons` + `flutter_native_splash`** *(dev_deps)* | توليد أيقونات Windows `.ico` وAndroid Adaptive وSplash فوري بدون وزن وقت التشغيل |

### حالة الأدوات على جهازك حالياً (تم التحقق منها فعلياً)
| الأداة | الحالة | المطلوب |
| :--- | :--- | :--- |
| Flutter `3.47.9` + Dart `3.13.7` | ✅ مثبّت (`D:\flutter\bin`) | جاهز |
| Android SDK | ✅ مثبّت (`D:\Android\Sdk` ومربوط بـ Flutter) | اختياري: إضافة `D:\Android\Sdk\platform-tools` إلى `PATH` لاستخدام `adb` من الطرفية |
| JDK 17 | ✅ مثبّت ومربوط بـ Flutter | جاهز |
| Visual Studio 2019 BuildTools (MSVC) | ✅ مثبّت (`enable-windows-desktop: true`) | جاهز (مع اختبار بناء تجريبي أو استخدام `windows-latest` في CI) |
| Node.js / Git / Python 3.13 / `gh` CLI | ✅ مثبّت | جاهز |
| **Inno Setup 6** | ❌ غير مثبّت | يُثبّت لإنتاج ملف التثبيت `Classico-Pro-Setup.exe` |
| **Supabase CLI** | ❌ غير مثبّت | يُثبّت لإدارة الـ Migrations ونشر Edge Functions |

---

## 3. المعمارية الهندسية للمشروع (Clean Feature-First Architecture)

نُنشئ المشروع داخل `C:\Users\Ayman\Desktop\Classico Pro` بهيكل نظيف يلتزم بـ **سقف صارم لحجم الملفات (`≤ 350–400 سطر` كحد أقصى)** و**فصل الطبقات** (`models/` · `data/` · `domain/` · `controllers/` · `desktop/` · `mobile/` · `widgets/`):

```text
Classico Pro/
├── lib/
│   ├── main.dart
│   ├── app.dart
│   ├── core/
│   │   ├── config/              # app_config.dart (مفتاح Ed25519 العام الخاص بـ Classico فقط، SUPABASE_URL و ANON_KEY من dart-define)
│   │   ├── database/            # Drift schema, tables, DAOs, composite indexes, migrations, WAL config, daily_summaries
│   │   ├── sync/                # Next-Gen SyncQueueEngine (Outbox + Coalescing + Causal Order + Dead-Letter + Delta Pull + Realtime)
│   │   ├── backup/              # BackupEngine (Gzip .cbk.gz + SHA-256 + AES-256-GCM + GFS Rotation + Cloud Pruning + Integrity Check)
│   │   ├── maintenance/         # SmartCacheCleaner (LRU images, temp files, WAL checkpoint/VACUUM, synced outbox purge, log rotation)
│   │   ├── accounting/          # Money (piasters int), PostingService (double-entry), ReversalService — مصدر حقيقة مالي وحيد
│   │   ├── inventory/           # Recipe/BOM Engine, StockMovementLedger (g/ml/pcs), WAC cost calculator
│   │   ├── transfers/           # Unified InvoiceTransferService (room ↔ room ↔ lounge ↔ credit customer)
│   │   ├── security/            # AccessControlService (License + RBAC + Visibility), Ed25519, HardwareId, PBKDF2/Argon2, AppLock
│   │   ├── diagnostics/         # Global Error Boundary + Rotating Local Structured Logger (no PII/secrets)
│   │   ├── ui_services/         # Unified QueuedDialogService, UUID ToastService, AutocompleteSuggestions, Celebration, UpdateService
│   │   ├── printing/            # Unified DocumentPrintService (Thermal 58/80mm Arabic Raster + Kitchen Bon + A4 PDF + PNG + Excel)
│   │   ├── theme/               # desktop_tokens.dart, mobile_tokens.dart, dark/light themes, Cairo RTL, textScaler (80–120%)
│   │   └── widgets/             # adaptive_shell, desktop_sidebar, kpi_strip, keyset_data_grid, sync_status_badge, sync_center_drawer
│   └── features/
│       ├── auth/                # LoginView + Shift Handover / PIN Quick Switch
│       ├── licensing/           # LicenseLockScreen, KeyActivation, Subscription Status, Multi-Device
│       ├── gaming_rooms/        # MonitoringView (غرف وأجهزة البلايستيشن) -> desktop/ & mobile/
│       ├── lounge_pos/          # LoungeView (الصالة + كاشير سريع + بون مطبخ) -> desktop/ & mobile/
│       ├── inventory_bom/       # MenuView المطوّر: أصناف بيع + خامات بالجرام + وصفات BOM + شراء + هالك + جرد
│       ├── customers/           # CustomersView (الآجل + دفتر السداد + دليل العملاء) -> desktop/ & mobile/
│       ├── expenses_hr/         # ExpensesView + الموظفين + الرواتب والسلف + الصلاحيات -> desktop/ & mobile/
│       ├── accounting_reports/  # اليومية/تقفيل الوردية + Z-Report + P&L + ميزان المراجعة + تحليلات
│       ├── archive/             # ArchiveView (7 تبويبات + بحث وPagination + تصدير) -> desktop/ & mobile/
│       ├── tournaments/         # TournamentsView (إقصاء/مجموعات/دوري/جوائز/حكم/تتويج PDF+QR)
│       ├── gamepad_tester/      # GamepadView (فحص الأذرع + Drift + Vibration + Polling Hz + Wizard + Scorecard)
│       └── settings/            # الهوية والشعار، إخفاء/إظهار الصفحات، الطابعات، النسخ الاحتياطي، الأجهزة المرتبطة
├── keygen_portal/               # 🔒 سري ومحلي فقط (زوج مفاتيح Ed25519 جديد خاص بـ Classico Pro — في .gitignore!)
│   └── ClassicoPro_Keygen_Local.html
├── public_tournament_web/       # بوابة البطولات العامة (Vue 3 + Vite على GitHub Pages — كما هي حالياً مع إصلاح الأخطاء وربطها بـ RPCs النظيفة)
├── supabase/
│   ├── migrations/              # مخطط Greenfield نظيف تماماً (01_schema..05_hardening) + RPCs ذرية + RLS مشددة
│   └── functions/               # portal-replace-serial + media/cleanup helpers
├── scripts/                     # build_all.ps1 + export_legacy_classico.mjs + import_to_clean_supabase.mjs + Inno Setup script
├── test/                        # اختبارات وحدة للمحاسبة + BOM بالجرام + التسعير الزمني + التراخيص
└── .github/workflows/           # release.yml (EXE + APK) + supabase-keepalive.yml
```

> [!TIP]
> **الفصل التام بين الكمبيوتر والموبايل:** كل ميزة تحتوي على مجلدَي `desktop/` (تصميم Command Center + جداول كثيفة + اختصارات كيبورد `F1–F12` + شريط حالة سفلي) و`mobile/` (بطاقات لمس كبيرة + Bottom Navigation + إجراءات سريعة بيد واحدة) يشتركان في نفس الـ Controllers والـ Database والـ Sync.

---

## 4. تصميم النظام المحاسبي ومخزون الكافيه بالجرام (Commercial-Grade Accounting & BOM)

### أ. مخزون الخامات والوصفات بالجرام (`BOM / Recipe Engine`)
1. **وحدات قياس دقيقة:**
   - **المواد الخام (`raw_ingredients`):** تُخزَّن بأصغر وحدة أساسية:
     - `g` (جرام: بن، شاي، سكر، نسكافيه، معسل، لبن بودرة...)
     - `ml` (ملليلتر: لبن، صوصات، شراب، عصائر مركزة...)
     - `pcs` (قطعة: كانز، مياه، أكواب ورق، فحم، شاليموه...)
   - **معاملات تحويل الشراء:** المشتري يدخل مثلاً "5 كجم بن بسعر 1800 ج" → النظام يحولها تلقائياً إلى **`+5000 g`** ويُحدِّث **متوسط التكلفة المرجح (WAC)** تلقائياً إلى **`0.36 ج/جرام`**.
2. **الوصفات (`recipes` & `recipe_items`):**
   - **صنف مباشر** (مثل بيبسي كانز): `1 × بيبسي كانز`.
   - **صنف مركب بوصفة** (مثل قهوة تركي محوج مظبوط): `10 g` بن + `8 g` سكر + `1 pcs` كوب/ملعقة = يحسب **تكلفة الكوب الحقيقية** و**هامش الربح %** تلقائياً!
   - **خيارات التخصيص (Modifiers)** *(مثل: زيادة سكر +10g، بدون لبن، حجم دبل ×2)* تعدّل الكمية المسحوبة بدقة!
3. **سجل حركات مخزنية غير قابل للتعديل (`stock_movements`):**
   - كل حركة (`purchase`, `sale_deduction`, `void_reversal`, `waste`, `stocktake_adjust`) تُسجَّل بـ UUID فريد وتُحسب الكمية المتبقية بالجمع التراكمي أو Snapshot محدّث داخل معاملة ذرية واحدة (`Transaction`) لمنع أي انحراف (Stock Drift).
   - **تنبيهات النواقص (Low-Stock Alerts):** تنبيه فوري عند وصول البن/الشاي/الأكواب إلى حد الطلب (`min_threshold`).

### ب. المحاسبة بالقيد المزدوج (Double-Entry — قوية داخلياً وبسيطة للكاشير)
- **تخزين مالي دقيق:** جميع المبالغ تُخزَّن كـ **أعداد صحيحة بالقروش (`BIGINT`, ×100)**، والكميات كـ `NUMERIC(14,4)` (صفر أخطاء فاصلة عائمة `0.1 + 0.2 != 0.3`).
- **دليل الحسابات الافتراضي (`ledger_accounts`):**
  - أصول: `1010` الصندوق/الدرج | `1020` فودافون كاش | `1030` إنستاباي | `1100` مخزون الخامات | `1200` ذمم العملاء (الآجل)
  - التزامات: `2010` ذمم الموردين | `2020` سلف/مستحقات موظفين
  - إيرادات: `4010` إيرادات أجهزة بلايستيشن | `4020` إيرادات الكافيه والصالة | `4030` إيرادات البطولات
  - تكاليف ومصروفات: `5010` تكلفة البضاعة المباعة (COGS — تُحسب تلقائياً بالجرام!) | `5020` الهالك والتالف | `5030` مصروفات تشغيلية | `5040` رواتب ومكافآت | `5050` عجز/زيادة الصندوق
- **مثال عملي لقيد بيع تلقائي عند إغلاق طلب "2 قهوة تركي (50 ج، تكلفة خامات 8.40 ج)" كاش:**
  - `مدين` الصندوق `+50.00` ← `دائن` إيرادات الكافيه `-50.00`
  - `مدين` COGS `+8.40` ← `دائن` مخزون الخامات `-8.40`
  - *(يُفرض توازن القيد تلقائياً عبر Trigger + RPC: مجموع المدين − الدائن = `0` وإلا تُرفض المعاملة!)*
- **قواعد السلامة المالية (Reversal Safety):**
  - ممنوع حذف أو تعديل فاتورة مغلقة أو قيد مرحّل؛ أي إلغاء أو خطأ يتم عبر **قيد عكسي (Void/Refund Reversal)** يرد المال + يعيد الجرامات للمخزون ويبقى أثره في سجل التدقيق (Audit Log).
- **دعم الدفع المختلط (Split Payment):** العميل يمكنه دفع جزء كاش + جزء إنستاباي + جزء آجل على حسابه.
- **تقفيل الوردية (Shift Closure / Z-Report):** الكاشير يُدخل الجرد الفعلي للدرج، فيحسب النظام (الرصيد الافتتاحي + المبيعات النقدية − المصروفات − المسحوبات = الرصيد المتوقع) ويُسجّل أي عجز/زيادة تلقائياً.
- **حسابات غرف البلايستيشن (مطابق 100% لمنطق كلاسيكو الحالي + تسعير ديناميكي):**
  - **نفس معادلة الاحتساب الحالية بالضبط** (بدون تغيير فلسفة المحاسبة التي اعتاد عليها المستخدمون):
    - `usedSeconds = floor((now - startTimeUtc) / 1000)` *(محسوبة بدقة حتى لو أُطفئ الجهاز أو قُطعت الكهرباء)*
    - `timeCost = (usedSeconds / 3600) × hourPrice` *(تُنفّذ داخلياً بالقروش الصحيحة `(usedSeconds * hourRatePiasters) ~/ 3600` مع تقريب عادل لمنع أي أخطاء فاصلة عائمة)*
    - **الوضع المفتوح / الدفع المسبق (`Prepaid`):** `remainingSeconds = max(0, prepaidSeconds - elapsed)` مع تنبيه بصري نابض عند بقاء **أقل من 5 دقائق** (`< 300s`).
    - لا تتغيّر `hourPrice` أو `prepaid` أثناء كون الجهاز `running` (نفس القيد الحالي لحماية الفاتورة المفتوحة).
  - **جدول أنواع وتسعير الأجهزة الديناميكي (`device_pricing_types`):**
    - يُدار بالكامل من **إعدادات التسعير** داخل لوحة الإدارة، ويأتي محمّلاً بافتراضيات جاهزة مع **إمكانية إضافة/تعديل/حذف أي نوع جديد بحرية** (مثل: `PS4 Single`، `PS4 Multi`، `PS5 Single`، `PS5 Multi`، `VIP`، `بلياردو`، `بينج بونج`، `ترابيزة`...).
    - كل نوع له: `id (UUID)`، `name`، `hourly_rate_piasters`، `category` (`playstation` / `table` / `other`)، `sort_order`، `is_active`.
  - **واجهة الأجهزة المطابقة للصورة المرفقة (مع إضافة الـ Dropdown):**
    - الجدول الرئيسي على اليمين بنفس الأعمدة المألوفة: `الجهاز (Timer)` | `البداية` | `الوقت المنقضي` | `المتبقي` | `السعر` | `الحالة`، وأزرار الإضافة أسفله: `+ إضافة PlayStation` | `+ إضافة ترابيزة` | `أخرى` | `🏆 البطولات`.
    - اللوحة الجانبية اليسرى **`إعدادات الجهاز`** تحتوي مباشرةً فوق خانة **`سعر الساعة`** على **قائمة منسدلة (`Dropdown: نوع الجهاز / الفئة`)** — بمجرد اختيار مثلاً `PS5 Multi` يتم **إدراج سعر الساعة تلقائياً** من إعدادات التسعير (مع إظهار الفئة المختارة على بطاقة/صف الجهاز)، ثم **`الدفع المسبق (Prepaid)`**، وزر **`إيقاف / محاسبة`**، وأسفلها **`ركن الطلبات`** (`عرض الكل` + بحث الصنف + الكمية `- 1 +` + `إضافة` + قائمة الطلبات + `إجمالي الطلبات`).
    - تنبيه ذكي اختياري للجلسات المفتوحة المنسية (مثلاً > 12 ساعة) بدلاً من تراكم أعداد مثل `1899:58:19` بدون تنبيه!

![المرجع البصري لواجهة الأجهزة الحالية — يُحافظ على نفس الترتيب مع إضافة Dropdown نوع الجهاز فوق سعر الساعة](./assets/devices_reference.jpg)

---

## 5. مصفوفة المطابقة الكاملة 100% (كل صفحة وميزة من البرنامج الحالي → الجديد)

> 📋 **المرجع التفصيلي سطراً بسطر:** تم فحص جميع ملفات `Classico V3` وحصر **كل تبويب فرعي ونافذة وزر وصلاحية و10 أخطاء مخفية سيتم إصلاحها** في ملف:
> **[classico_v3_full_audit_checklist.md](./FEATURE_AUDIT_V3.md)**

| # | الصفحة الحالية (`classico-v3`) | التبويبات/الوظائف الحالية | مقابلها في `Classico Pro` (مع الترقية) |
| :--- | :--- | :--- | :--- |
| 1 | `/login` (`LoginView`) | تسجيل دخول موظفين/مدير | `auth/` (تسجيل دخول + قفل PIN سريع لتبديل الكاشير + سجل حضور اختياري) |
| 2 | `/subscriptions`, `/payment`, `/waiting` | حالة الاشتراك، تجربة مجانية، فودافون كاش/إنستاباي، انتظار موافقة | `licensing/` (مفاتيح **Ed25519** مثل `Count Marble` + تجربة 7 أيام + تفعيل فوري + قفل أنيق عند الانتهاء) |
| 3 | `/` (`MonitoringView`) | بطاقات/جدول الأجهزة، تايمر حي، `hourPrice`، دفع مسبق (`Prepaid`) مع تنبيه `< 5 دقائق`، `ركن الطلبات`، فاتورة، بون مطبخ، أزرار `+ PlayStation` / `+ ترابيزة` / `أخرى` / `🏆 البطولات` | `gaming_rooms/` (**نفس التصميم ومعادلة الوقت بالضبط +** قائمة منسدلة **`نوع الجهاز / الفئة`** فوق `سعر الساعة` + **ترحيل مباشر للصالة + نقل جلسة بين الأجهزة** + ترحيل آجل يحفظ الأصناف ويخصم الخامات بالجرام) |
| 4 | `/lounge` (`LoungeView`) | ترابيزات/فواتير صالة، طلبات، كاش/آجل، فاتورة، ترحيل لجهاز نشط | `lounge_pos/` (**نفس الوظائف +** ترحيل ذكي متبادل `صالة ↔ غرفة` مع حفظ المصدر والسعر وسجل التدقيق + كاشير سريع Takeaway + دفع مختلط + خصم BOM + بون بار) |
| 5 | `/customers` (`CustomersView`) | عملاء الآجل، إضافة دين/سداد، دليل أسماء، كشف حساب | `customers/` (**توحيد `clientsDir` و`customers` في جدول واحد + إصلاح تكرار الدفعات الجزئية وتضخم الـ BI + ربط إلزامي بـ `processed_by` + إلغاء بقيد عكسي + حد ائتماني + طباعة كشف حساب PDF حقيقي + تذكير واتساب**) |
| 6 | `/expenses` (`ExpensesView`) | تسجيل مصروفات وتصنيفات وعرض السجل | `expenses_hr/` (**نفس الوظائف +** فواتير مشتريات خامات وموردين، هالك، ربط تلقائي بالصندوق والقيد المزدوج) |
| 7 | `/menu` (`MenuView`) | أصناف قائمة الأسعار، إضافة/تعديل | `inventory_bom/` (**نفس الوظائف +** خامات بالجرام/مل/قطعة، وصفات BOM، حساب تكلفة وربح، جرد وتسوية) |
| 8 | `/archive` (`ArchiveView`) | **7 تبويبات:** `devices`, `lounge`, `customers`, `expenses`, `salaries`, `tournaments`, `global` | `archive/` (نفس الـ 7 تبويبات + Pagination سريع + بحث فوري + إلغاء بقيد عكسي للمدير فقط + تصدير Excel/PDF) |
| 9 | `/gamepad` (`GamepadView`) | اختبار أزرار ومحاور، قياس Drift، اهتزاز Rumble، Polling Hz، بطارية، معالج معايرة Wizard، طباعة/صورة Scorecard | `gamepad_tester/` (عبر `gamepads` + `win32_gamepad` على Windows؛ **ملاحظة تقنية:** قراءة بطارية XInput مدعومة على ويندوز، أما حساسات شريحة DualSense/DS4 العميقة فقد تتطلب إضافة HIDAPI في مرحلة لاحقة) |
| 10 | `/settings` (`SettingsView`) | **9 تبويبات:** `staff`, `salaries`, `journal`, `reports`, `analytics`, `activity`, `identity`, `system`, `subscription` | `settings/` + `accounting_reports/` + `expenses_hr/` (جميع الـ 9 تبويبات بالكامل + **قسم إعدادات تسعير الأجهزة `PS4/PS5 Single/Multi` وإضافة أنواع مخصصة** + P&L الحقيقي + ميزان مراجعة + صيانة وتنظيف أرشيف + نسخ واستعادة مشفرة + إخفاء/إظهار الصفحات + تكبير/تصغير الخط + الوضع الليلي/النهاري) |
| 11 | `/multi-device` (`MultiDeviceTab`) | ربط أجهزة وفروع بمفاتيح وتسمية الجهاز | `licensing/` (نفس نظام **Count Marble**: `linked_device_grants` + طلب ربط حي Realtime + **صلاحيات RBAC مخصصة لكل جهاز فرعي**) |
| 12 | `/tournaments` (`TournamentsView`) | إقصاء، مجموعات، دوري، موافقة لاعبين، سداد جزئي، حكم، شعارات، جوائز، QR، تقرير تتويج PDF/صورة | `tournaments/` (نفس النظام بالكامل + ربط رسوم الاشتراك وجوائز البطولة بالخزنة والقيد المزدوج!) |
| 13 | `/tournaments/register` (`PublicRegister`) | تسجيل عام للاعبين + تسجيل دخول لاعب (`get_public_tournament`, `register_public_player`, `verify_player_login`) | `public_tournament_web/` (**نفس صفحة الويب Vue 3 + Vite الحالية على GitHub Pages** متصلة بـ RPCs النظيفة عبر `public_slug` بدلاً من `machine_id`، مع إصلاح `isNicknameTaken` وحالة اللاعب المعلّق وإغلاق التسجيل المتأخر وترتيب الدوري!) |
| 14 | `OwnerPortal.html` + `PortalView` + `OwnerPortalTab` | إدارة طلبات ومفاتيح المشتركين | **`keygen_portal/` المحلي (مثل Count Marble)** + Edge Function `portal-replace-serial` + `license_controls` لإيقاف/تمديد/نقل التراخيص عن بُعد |
| 15 | **أدوات الـ Navbar** | تحديث، تكبير الخط (80–120%)، Dark/Light، ملء الشاشة، مؤشر جودة الاتصال، خروج، Splash، تحديث تلقائي | جميعها مضمّنة داخل `adaptive_shell` + `desktop_status_bar` + `update_service` |
| 16 | **الطباعة (`printSystem.js`)** | إيصال 58/80mm، بون طلب، كشف حساب، تقرير تتويج | `core/printing/` (محرك Raster عربي واضح بدون تقطّع حروف + A4 PDF + مشاركة واتساب/صورة) |

> [!NOTE]
> يُلغى بالكامل كل من **`server.js`** و**`localtunnel`** و**`hide_server.vbs`** و**`electron/`** لأن التطبيق الأصلي + Drift SQLite + Supabase Realtime يُغني عنها تماماً، مما يقضي على مشاكل فتح البورت 3000 وتعطل الجدار الناري وتضخم الرامات.

---

## 6. نظام المزامنة أوفلاين الحديث + ترشيد باقة Supabase المجانية

وفق أفضل ممارسات **Supabase Offline-First & Free-Tier Optimization**:

### أ. طابور المزامنة الحديث (`SyncQueueEngine` + `sync_outbox`)
1. **القراءة المحلية الفورية دائماً (`Drift SQLite`):** كل عملية بيع/غرفة/طلب/مصروف تتم محلياً في `< 15 ms` حتى عند انقطاع الإنترنت أياماً.
2. **كتابة ذرية في Outbox:** كل تعديل يُكتب مع صف في `sync_outbox` داخل **معاملة SQLite واحدة** ويحمل:
   - `mutation_id` (UUIDv4 **Idempotency Key** — الخادم يمنع التكرار نهائياً حتى لو أُعيد الإرسال 10 مرات).
   - `dependency_group` / `causal_order` (ترتيب سببي إلزامي: العميل قبل قيده، الخامة قبل وصفتها، رأس القيد قبل سطوره — صفر أخطاء FK!).
   - `status`: `pending` → `in_flight` → `synced` | `retry_wait` | **`needs_review` (Dead-Letter Queue — لا يُفقد أي تعديل مالي بصمت أبداً!)**.
3. **ضغط ودمج العمليات المتكررة (`Coalescing / Compaction`):** إذا عدّل الكاشير مسودة جهاز أو ملاحظة 5 مرات أوفلاين، يدمجها الطابور في **عملية رفع نهائية واحدة فقط** *(ممنوع دمج القيود المالية أو حركات المخزون — تبقى Append-Only!)*.
4. **الرفع المجمّع (`Batched RPC Push`):** يرفع حتى **50 عملية في طلب RPC واحد** بدلاً من 50 اتصال HTTP منفصل، مع قفل **`Single-Flight Mutex`** لمنع تداخل دورتَي مزامنة.
5. **Backoff ذكي + Jitter:** إعادة محاولة تصاعدية (`2s → 5s → 15s → 45s → 2m → 10m`) تتوقف فوراً عند غياب الشبكة أو في الخلفية.
6. **مركز حالة المزامنة (`Sync Center`):** بالضغط على شارة الاتصال في الهيدر تظهر: عدد العمليات المعلّقة، شريط التقدم، زر `مزامنة الآن`، تفاصيل أي عملية في `needs_review` مع خيار إعادة المحاولة أو التصدير الآمن.

### ب. المزامنة التفاضلية والتواصل اللحظي بين EXE و APK
- **ممنوع `select('*')`:** كل استعلام يحدد الأعمدة المطلوبة فقط + فهارس `(tenant_id, updated_at)` + صفحات محدودة (`limit 200`).
- يسحب كل جهاز الصفوف المعدّلة فقط بعد مؤشر **`updated_at > last_cursor`** مع دعم الحذف الناعم (`deleted_at`).
- عند أي حفظ في **Windows** يُرسل **Supabase Realtime** إشارة خفيفة فقط (بدون نقل كامل البيانات) فتسحب نسخة **Android** الـ Delta خلال أقل من ثانية!
- **حل التعارضات:** القيود وحركات المخزون **Append-Only** (لا Last-Write-Wins أبداً!)؛ الجلسات المفتوحة تستخدم `version` + **دمج على مستوى الحقول (Field-Level Merge)**.

### ج. ميزانية باقة Supabase المجانية (أهداف صارمة)
- **استهلاك القاعدة:** `< 500 MB` | **Egress الشهري:** `< 5 GB` | **Storage:** `< 1 GB`.
- **إيقاف الاستطلاع الزائد:** لا Polling كل 60 ثانية للاشتراك طالما قناة Realtime `license_controls` متصلة؛ وتوقف المهام الخلفية عند تصغير النافذة/الخمول.
- **ضغط الصور واللوجو:** WebP بحد أقصى `512px/1024px` (~15–60KB) في **Supabase Storage (أو Cloudflare R2 اختيارياً)** مع `content_hash` — **ممنوع Base64 في الجداول**.
- **Workflow الحفظ النشط (`supabase-keepalive.yml`)** كل 3 أيام لمنع تجميد المشروع المجاني.

### د. معمارية الشجرة المعزولة والتزامن اللحظي الثنائي (`Zero-Leakage Tenant Tree`)
كل مشترك رئيسي (`X`) يمثّل **شجرة مستقلة ومعزولة 100%** عن أي مشترك آخر (`Y`):

```mermaid
flowchart TB
    subgraph TreeA["شجرة المشترك A (tenant_id = A)"]
        MA["الجهاز الرئيسي (Master)"]
        FA1["جهاز فرعي 1 (Windows - كاشير)"]
        FA2["جهاز فرعي 2 (Android - ويتر/مشرف)"]
        MA <-->|"Realtime Private: tenant:A + RBAC"| FA1
        MA <-->|"Realtime Private: tenant:A + RBAC"| FA2
        FA1 <-->|"Delta عبر السيرفر (ضمن الصلاحيات)"| FA2
    end
    subgraph TreeB["شجرة المشترك B (tenant_id = B)"]
        MB["الجهاز الرئيسي (Master)"]
        FB1["جهاز فرعي 1 (Android)"]
        MB <-->|"Realtime Private: tenant:B + RBAC"| FB1
    end
    TreeA -. "محجوب كلياً (RLS + JWT + Storage + Trigger)" .- TreeB
```

- **تزامن ثنائي حقيقي (`Master ↔ Sub ↔ Sub`) داخل نفس الشجرة فقط:**
  - من **الرئيسي → الفرعي:** تعديل سعر، إضافة صنف/خامة، تغيير صلاحية، سحب ارتباط، أو فتح غرفة → يصل خلال ثانية عبر إشارة Realtime ثم Delta Pull.
  - من **الفرعي → الرئيسي وبقية الشجرة:** فتح جلسة، إضافة طلب مشروب، سداد، إلخ (حسب صلاحيات الجهاز الممنوحة من الرئيسي!) → يُرفع عبر `sync_outbox` → يظهر لحظياً عند الرئيسي وبقية الأجهزة المرتبطة.
  - **سحب الصلاحية أو فك الارتباط لحظي:** بمجرد تغيير الصلاحية أو تعطيل الجهاز من الرئيسي، يُقفل محلياً خلال ثانية **ويُرفض فورياً على السيرفر أيضاً**.
- **5 طبقات دفاع صارمة لمنع أي تسريبات بين الأشجار:**
  1. **هوية موقعة من السيرفر (بدون `x-machine-id` قابل للتزوير!):** يحصل كل جهاز (رئيسي أو فرعي) على جلسة **`Supabase Auth / JWT` قصيرة العمر** تحمل `tenant_id` و`device_id` و`role` موقعة رقمياً من الخادم — لا يستطيع العميل تزويرها.
  2. **`RLS` صارمة على كل جدول:** `USING (tenant_id = auth_tenant_id())` — **صفر سياسات `USING (TRUE)`** على بيانات الأعمال أو التراخيص. وقيد DB Trigger يمنع ربط أي جهاز بشجرتين في نفس الوقت أو إنشاء شجرة مستقلة لجهاز فرعي!
  3. **فرض الصلاحيات داخل السيرفر (`Server-Side RBAC`):** الصلاحيات ليست إخفاء أزرار فقط؛ كل RPC حساس (أسعار، خصومات، تقفيل وردية، قيد عكسي، مصروفات، مرتبات، إدارة أجهزة) يفحص `tenant_devices.permissions_json` وحالة `is_active` **داخل Postgres نفسه** ويرفض أي عملية غير مصرح بها حتى لو أُرسلت من خارج الواجهة! *(مع دعم `branch_id` داخل الشجرة لتقييد كل جهاز فرعي بفرعه أو فتح عرض كل الفروع للمالك).*
  4. **قنوات `Realtime` خاصة ومشفرة الصلاحيات (`Private Broadcast Channels`):** قناة `tenant:<tenant_id>` محمية بسياسة `realtime.messages` تمنع أي جهاز من شجرة `A` من التنصت على شجرة `B`، وتبث **إشارة رقمية خفيفة فقط** (`{ table, updated_at }`) دون أي أسماء أو أرقام هواتف أو مبالغ!
  5. **عزل التخزين المحلي والملفات السحابية:** مسارات Storage مفصولة ببادئة `tenants/<tenant_id>/...` ومحمية بـ Storage RLS؛ وعند **فك ارتباط جهاز فرعي أو نقله لشجرة جديدة** يُفرض **مسح آمن للبيانات المحلية (Local Wipe)** لمنع تسرب بيانات كافيه `X` إلى كافيه `Y`!
- **اختبار عزل واختراق آلي إلزامي (`Cross-Tree Isolation Tests`):** قبل الإطلاق نثبت آلياً أن شجرة `A` لا ترى ولا تعدّل ولا تستقبل إشارات Realtime ولا ملفات شجرة `B`، وأن جهازاً فرعياً بصلاحية `view` يُرفض سيرفرياً عند محاولة الكتابة!

---

## 7. نظام الحماية والتراخيص وبورتال المفاتيح — مطابق لـ `CountMarble` بالكامل (مع فصل تام وتحسين أمني)

يُبنى نظام مستقل **100% خاص بـ Classico Pro** (زوج مفاتيح `Ed25519` جديد تماماً + حساب Supabase منفصل)، لكنه **يقلّد نفس تجربة وبنية `CountMarble` الناجحة بالكامل**:

### أ. صيغة المعرّفات ومفاتيح التفعيل
- **معرّف الجهاز (`Hardware ID / Serial`):** بصيغة `CP-WIN-XXXX-XXXX-XXXX` (ويندوز) و`CP-AND-XXXX-XXXX-XXXX` (أندرويد) و`CP-WEB-XXXX-XXXX-XXXX` (ويب).
- **مفتاح التفعيل الموقّع بـ `Ed25519`:** بصيغة **`CP1.<base64url(payload)>.<base64url(signature)>`** (نفس أسلوب `CM1.payload.signature`).
- يحمل التطبيق (`EXE` و`APK`) **المفتاح العام (Public Key) فقط** للتحقق محلياً حتى أوفلاين؛ والمفتاح الخاص يبقى **حصراً على جهازك** داخل البورتال المحلي.
- يحتوي الـ Payload الموقّع على: اسم الكافيه/الصالة + `device_serial` + تاريخ الانتهاء (`expires_at`) + الحد الأقصى للأجهزة (`max_devices`) + نوع الخطة (`trial/monthly/yearly/custom`).

### ب. بورتال المالك المحلي (`keygen_portal/ClassicoPro_Keygen_Local.html`)
مُدرج في `.gitignore` ولا يُرفع إلى GitHub أبداً، ويضم **نفس وظائف بورتال `CountMarble` بالكامل**:
1. **توليد مفتاح تفعيل جديد (`Generate Key`):** إدخال اسم الكافيه + `Hardware Serial` + اختيار المدة (أزرار سريعة أو مدة مخصصة) + `max_devices` → **نسخ المفتاح** أو **تنزيل شهادة التفعيل**.
2. **التحقق من صحة أي مفتاح (`Verify Key`):** فحص توقيع `Ed25519` وعرض تفاصيل المفتاح محلياً بدون إنترنت.
3. **قاعدة بيانات سجل الإصدارات المحلية (`portal_db.json`):** ربط مباشر بملف محلي عبر File System Access API لحفظ كل المفاتيح المصدّرة وسجل العملاء على جهازك فقط.
4. **إدارة الاشتراكات السحابية (`license_controls` + بحث فوري):**
   - تعديل حالة الاشتراك عن بُعد (`active` / `suspended` / `revoked`) مع سبب الإيقاف الذي يظهر للمشترك.
   - **تمديد أو إنقاص الأيام (`adjust_days`)** بأزرار `+/-` أو تحديد تاريخ انتهاء مخصص.
   - تعديل سقف الأجهزة المسموحة (`max_devices` من 1 إلى 50).
   - مزامنة تلقائية لتاريخ الأساس من آخر مفتاح مولّد.
5. **نقل الاشتراك لجهاز جديد (`Replace Device Modal`):** عند تغيير أو فرمتة جهاز العميل، ينقل البورتال الاشتراك والبيانات للسيريال الجديد عبر Edge Function **`portal-replace-serial`** المحمية بـ `PORTAL_ADMIN_SECRET` على السيرفر فقط.
6. **إضافة جهاز فرعي مربوط مباشرة (`Add Linked Device Modal`):** ربط جهاز فرعي (`EXE` أو `APK`) باسم الموظف/الفرع ليرث اشتراك الجهاز الرئيسي فوراً.

### ج. تجربة المستخدم داخل التطبيق (`EXE` & `APK`)
- **فترة تجريبية تلقائية (7 أيام)** + فحص **Anti-Clock-Tampering** ضد إرجاع تاريخ الجهاز (مع `rpc_server_now()` عند الاتصال).
- **بطاقة التفعيل (`LicenseActivationCard`):** عرض `Hardware ID` قابل للنسخ + حقل لصق مفتاح `CP1.payload.signature` + زر **لصق وتفعيل** + زر **مزامنة حالة الترخيص** + **قفل أنيق (`LicenseLockScreen`)** عند الانتهاء أو الإيقاف.
- **الربط متعدد الأجهزة بموافقة فورية (`Consent-Based Realtime Handshake` — مطابق لـ `DeviceLinkRequestService`):**
  1. المالك (الجهاز الرئيسي) يرسل طلب ربط للسيريال الفرعي مع اختيار الدور وصلاحيات RBAC الدقيقة.
  2. الجهاز الفرعي يستقبل الطلب **لحظياً عبر Supabase Realtime** (أو عند فتح التطبيق أوفلاين).
  3. الموظف على الجهاز الفرعي **يوافق أو يرفض** صراحةً (مع تصفير آمن لأي بيانات قديمة محلية قبل الانضمام).
  4. الموافقة تنفّذ RPC ذري (`rpc_approve_device_link_request`) يُنشئ `linked_device_grants` + `tenant_devices` → يرث الجهاز الفرعي الاشتراك والصلاحيات فوراً بدون مفتاح إضافي، وتُطبَّق أي تعديلات صلاحيات أو إلغاء ربط لحظياً بدون إعادة تشغيل!
  5. إمكانية **فض الارتباط (`Unlink`)** من الجهاز الفرعي والعودة كجهاز مستقل.

### د. تحسينات الأمان (أقوى من النسخة القديمة ومسودة CountMarble الأولى)
- **RLS مشددة ومربوطة بـ `tenant_id`:** منع أي `USING (TRUE)` مفتوح على بيانات المشتركين أو المفاتيح، وتثبيت `SET search_path = public` وإلغاء `EXECUTE` عن `PUBLIC/anon` للدوال الداخلية (نفس منهج `18_security_and_free_tier_hardening.sql`).
- **تشفير كلمات مرور الموظفين:** **PBKDF2/Argon2 + Salt** (ممنوع نص صريح!).
- **سجل تدقيق غير قابل للتعديل (`audit_logs`):** Trigger يمنع `UPDATE` و`DELETE` نهائياً.
- **تشويش الإنتاج وتأمين التوكنات:** `--obfuscate --split-debug-info=...` + `flutter_secure_storage` + منع تخزين `service_role` أو `github-token` داخل التطبيق أو Git.

---

## 8. هندسة الرامات والأداء (RAM & Performance Budget)

| الجانب | التطبيق القديم (Electron) | `Classico Pro` (**Windows `.exe`**) | `Classico Pro` (**Android `.apk`**) |
| :--- | :--- | :--- | :--- |
| استهلاك RAM (خامل / تشغيلي) | ~250–600 MB | **~60–140 MB** | **~90–180 MB** |
| حجم ملف التثبيت | ~90–150 MB | **~15–30 MB** *(مثبّت `Inno Setup 6`)* | **~22–40 MB** *(`--split-per-abi`)* |
| استهلاك المعالج وقت السكون | متوسط (Chromium + Node) | **~0–1%** | منخفض جداً وموفّر للبطارية |
| زمن الإقلاع حتى شاشة الأجهزة | 3–6 ثوانٍ (+ انتظار `server.js`) | **< 1.0 ثانية** | **< 1.0 ثانية** |
| أقل مواصفات تشغيل مريحة | 8 GB RAM مفضّل | **4 GB RAM** *(بدون بورت 3000 أو Node)* | **3–4 GB RAM** |
| عداد الثواني لـ 20 جهاز بلايستيشن | إعادة رسم React/Vue لكل كارت | **مؤقت واحد مشترك + `ValueNotifier` معزول لكل جهاز** | نفسه |
| الأرشيف (10,000+ فاتورة) | تحميل JSON بالكامل في الذاكرة! | **Keyset Pagination (`LIMIT 50`) + `ListView.builder`** | نفسه |
| توليد PDF/Excel وضغط الصور | يجمّد واجهة المستخدم أحياناً | **معزول داخل `Isolate.run`** | نفسه |
| تخزين الصور/الشعارات | Base64 ضخم داخل `database.json` | **ملفات مضغوطة WebP + `ResizeImage` بحد أقصى للذاكرة** | نفسه |
| قاعدة البيانات المحلية | `database.json` يُكتب بالكامل (~817KB+) | **SQLite WAL Mode + فهارس تغطية + `VACUUM` مشروط** | نفسه |
| تنظيف الموارد | تراكم مستمعين | **`autoDispose` + إلغاء كل `Stream`/`RealtimeChannel`/`Controller`** | نفسه |

---

## 9. خطة التصدير، بناء مشروع Supabase الجديد "على نظافة"، وترحيل البيانات

> [!IMPORTANT]
> **الفصل الكامل بين الحسابين:**
> مشروع **`CountMarble`** (`tzhxoutkaaeluewrazri`) على حساب Supabase **منفصل تماماً** ولا يُلمَس ولا يُرتبط بـ `Classico Pro` بأي شكل.
> مشروع **`Classico Pro`** سيُبنى بملفات Migrations مستقلة تماماً تُطبَّق على **مشروع Supabase جديد كلياً ونظيف** على حساب **Classico**، مع تمرير `SUPABASE_URL` و`SUPABASE_ANON_KEY` عبر `--dart-define` وGitHub Secrets فقط (لا قيم ثابتة في الكود أبداً).

> [!CAUTION]
> **ممنوع حذف المشروع القديم (`qhlxmdbvvqelgbyzpugt`) قبل إتمام الخطوة 1 والخطوة 4 بالكامل!**
> الفحص للقراءة فقط أكّد وجود **3 مشتركين نشطين** و**1 مفتاح غير مستخدم** على المشروع القديم، بالإضافة لبيانات `cloud_backups` لكل مشترك.

### استراتيجية الحفاظ الكامل على داتا المستخدمين المخزنة والبناء النظيف (5 خطوات آمنة):
> **قاعدة ذهبية وقت النقل:** لن تُفقد **أي معلومة واحدة** من بيانات أي مستخدم مخزنة (سواء سحابياً في `cloud_backups` أو محلياً في `database.json`) — كل مشترك ينتقل بكامل تاريخه وحساباته وعملائه وأجهزته وقائمة أسعاره ومصروفاته ورواتبه وبطولاته وإعداداته وأيام اشتراكه المتبقية!

1. **الخطوة 1 — التصدير الاحتياطي الكامل من المشروع القديم (قبل الحذف!):**
   - تصدير كامل للجداول من لوحة Supabase للمشروع القديم `qhlxmdbvvqelgbyzpugt` (أو عبر سكربت `scripts/export_legacy_classico.mjs` محلياً باستخدام مفتاح التصدير خارج Git):
     - `subscriptions` (3 مشتركين نشطين)
     - `cloud_backups` (البيانات الكاملة لكل مشترك)
     - `subscription_keys` (1 مفتاح غير مستخدم)
     - `subscription_logs`
   - حفظ نسخة مشفرة محلياً خارج المشروع + نسخة اختبار من `database.json` الحالي (4 أجهزة، 156 صنف منيو، 260 جلسة، 309 فاتورة صالة، 11 عميل، 6 مستخدمين، 86 مصروف، 29 راتب).
2. **الخطوة 2 — إنشاء مشروع Supabase جديد "على نظافة" على حساب Classico:**
   - بعد الانتهاء من بناء التطبيق محلياً، يُنشأ مشروع جديد تماماً على حساب **Classico** (ويُحذف القديم لاحقاً بعد التأكد 100%).
   - تشغيل ملفات `supabase/migrations/` بالترتيب لبناء **مخطط Greenfield نظيف بدون أي بادئة `cp_` أو مخلفات قديمة**:
     - `tenants`, `branches`, `tenant_devices`, `users`, `device_pricing_types`, `gaming_devices`, `sessions`
     - `raw_ingredients`, `menu_items`, `recipes`, `recipe_items`, `stock_movements`
     - `lounge_invoices`, `customers`, `customer_ledger`, `ledger_accounts`, `journal_entries`, `journal_lines`, `daily_financial_summaries`
     - `expenses`, `salary_records`, `tournaments`, `tournament_players`, `tournament_matches`, `tournament_payments`
     - `license_controls`, `linked_device_grants`, `device_link_requests`, `processed_mutations` *(Idempotency)*, `audit_logs`
     - *(محلياً داخل Drift إضافة إلى ذلك: `sync_outbox` + `sync_cursors` + `cache_meta`)*
   - تطبيق **RLS مشددة من اليوم الأول** (بدون ثغرة `USING (TRUE)` على `subscriptions`، وبدون كشف `subscription_keys` غير المستخدمة، وبدون الاعتماد على هيدر `x-machine-id` القابل للتزوير، وبإغلاق `search_path` على كل الدوال!).
   - نشر Edge Function **`portal-replace-serial`** بـ `PORTAL_ADMIN_SECRET` خاص بـ Classico فقط، وتوليد **زوج مفاتيح Ed25519 جديد تماماً** مستقل عن `CountMarble`.
3. **الخطوة 3 — سكربت الاستيراد الذكي (`scripts/import_to_clean_supabase.mjs` — Idempotent):**
   - يقرأ ملف التصدير المصدّر في الخطوة 1 (أو `database.json` المحلي للتجربة).
   - يحوّل كل معرّف قديم إلى **UUID** مع الاحتفاظ بـ `legacy_machine_id` و`legacy_id` للمطابقة.
   - يُنشئ لكل مشترك حالي سجل `tenants` + اشتراكه في `license_controls` بنفس **الأيام المتبقية وعدد الأجهزة (`max_devices`)** + توليد مفتاح **`CP1.payload.signature`** جديد من بورتال `ClassicoPro_Keygen_Local.html` لتسليمه للمشترك (واحتفاظه بسجل الإصدار داخل `portal_db.json`!).
   - يشفّر كلمات مرور الموظفين (**PBKDF2/Argon2 + Salt**).
   - ينقل **كامل الداتا المخزنة للمستخدم 1:1**: الأجهزة وأسعارها (حتى الجلسات المفتوحة وقت النقل إن وُجدت)، والمنيو الكامل (كأصناف جاهزة للبيع حتى يضيف المالك الوصفات بالجرام متى شاء)، وأرشيف الجلسات، وفواتير الصالة وأرشيفها، ودليل العملاء وجميع مديونياتهم مع **قيود افتتاحية متوازنة لأرصدة الآجل**، والمصروفات، والرواتب والسلف، والبطولات وأرشيفها، وسجل النشاط، واسم الصالة وإعداداتها، ويرفع أي شعار `appLogo` مضغوطاً **WebP** بدلاً من Base64.
4. **الخطوة 4 — المطابقة المالية الآلية (Reconciliation Verification):**
   - يطبع السكربت تقريراً آلياً يقارن القديم مقابل الجديد لكل مشترك (عدد الأجهزة، المنيو، العملاء، مديونية كل عميل بالقرش، إجمالي مبيعات الأجهزة والصالة والمصروفات والرواتب).
   - **شرط العبور:** فرق مالي = **`0.00 ج`** تماماً لكل مشترك + اختبار تسجيل دخول وتجربة **EXE + APK** معاً على المشروع الجديد.
5. **الخطوة 5 — التحويل ثم حذف المشروع القديم:**
   - تسليم نسخة `Classico Pro` (والمفاتيح الجديدة) للـ 3 مشتركين النشطين والتأكد من عملهم بالكامل على المشروع الجديد.
   - **بعد ذلك فقط:** أخذ أرشيف نهائي وحذف المشروع القديم `qhlxmdbvvqelgbyzpugt` من حساب Classico على نظافة (وتبقى **تلك الثغرات الأمنية الثلاث** من المشروع القديم مُغلقة إلى الأبد!).

---

## 10. خطة التنفيذ المقسّمة إلى سبرنتات ببوابات تحقق إلزامية (`Sprint 0` → `Sprint 9`)

> **قاعدة التنفيذ الحديدية:** لا يبدأ أي Sprint جديد قبل اجتياز **بوابة التحقق (`Exit Gate`)** للسبرنت الحالي بنسبة **100%** (صفر أخطاء في `flutter analyze`، صفر ملفات `> 400` سطر، ونجاح اختبارات الوحدة المطلوبة).

| Sprint | الهدف والنطاق المحدد | المهارة الأساسية الواحدة (بدون تداخل) | بوابة التحقق الإلزامية (`Exit Gate`) |
| :--- | :--- | :--- | :--- |
| **Sprint 0 — التجهيز وفك التعارضات** | تثبيت `Inno Setup 6` + `Supabase CLI` + إضافتَي `Dart & Flutter` و`Context7`؛ إنشاء `Classico Pro` (`flutter create`) + `.gitignore` صارم + `AGENTS.md` (قوانين منع الهلوسة) + `analysis_options.yaml` المتشدد + سكربت فحص `≤400 سطر` + تثبيت الحزم المتوافقة فقط (بعد فحص `flutter pub add`) | `github-release-hygiene` | `flutter analyze` = 0 errors + `flutter build windows --debug` تجريبي ينجح + سكربت `check_line_limits` يعمل |
| **Sprint 1 — الأساس والأنظمة الموحدة والهوية** | بناء `AppTokens` (Dark/Light)، خط `Cairo` محلي، `phosphor_flutter` (`Duotone`/`Fill`/`Regular`)، `QueuedDialogService`، `ToastService` (UUID)، `Logger` المتدوّر، `ErrorBoundary`، `adaptive_shell` (`desktop/` + `mobile/` + `textScaler 80–120%` + `Status Bar`) | `flutter-crossplatform-rtl` | `EXE` و`APK` يفتحان في `<1 ثانية` بـ Dark/Light ممتاز وRTL سليم + 0 overflow على `360dp` و`1280dp` |
| **Sprint 2 — مخطط Supabase النظيف + عزل الأشجار + التراخيص** | كتابة `supabase/migrations/` (Greenfield متطابق 1:1 مع Drift) + `RLS tenant_id` صارمة + `device-exchange-token` (JWT موقّع يحمل `tenant_id`/`device_id`/`role` بدون إرهاق الكاشير!) + `Server-Side RBAC` + Triggers منع ربط جهاز بشجرتين + `Private Realtime` + `keygen_portal/` المحلي (`CP1.payload.signature`) + `portal-replace-serial` + `LicenseService` & `DeviceLinkRequestService` | `supabase-offline-budget` *(التصميم)* ثم `supabase` *(SQL)* | توليد مفتاح `CP1` وتفعيله أوفلاين + فحص SQL linter محلي نظيف + تأكيد عدم وجود أي `USING (TRUE)` أو `x-machine-id` |
| **Sprint 3 — النواة المحاسبية والمخزون بالجرام والترحيل** | بناء `Drift` schema + DAOs + فهارس تغطية + `daily_financial_summaries` + `Money` (قروش `int`) + `PostingService` + `ReversalService` + `Recipe/BOM` (`g`/`ml`/`pcs` + `WAC`) + `InvoiceTransferService` (كل الاتجاهات: `غرفة ↔ غرفة ↔ صالة ↔ عميل آجل`) + معادلة وقت الغرف الدقيقة | `accounting-logic-guard` | اجتياز **100%** من اختبارات `flutter test`: توازن القيد المزدوج، خصم الجرامات، `WAC`، `Reversal`، والترحيل الكامل بلا فقد قرش |
| **Sprint 4 — طابور المزامنة الحديث + النسخ المضغوطة + الكاش** | بناء `SyncQueueEngine` (`sync_outbox` + `Coalescing` + `causal_order` + `Batched RPC` + `Dead-Letter Queue` + `Sync Center UI` + `Private Realtime` ثنائي الاتجاه `Master ↔ Sub ↔ Sub` + سحب صلاحيات لحظي) + `BackupEngine` (`.cbk.gz` + `SHA-256` + `AES-256-GCM` + `GFS` + `Cloud Pruning`) + `SmartCacheCleaner` | `supabase-offline-budget` | تعديل أوفلاين → عودة نت → وصول لحظي بلا تكرار + **`Cross-Tree Isolation Tests` (100% pass)** + اختبار استعادة نسخة مضغوطة + تنظيف كاش آمن |
| **Sprint 5 — الشاشات التشغيلية اليومية (Desktop + Mobile)** | بناء `auth/` (دخول + PIN سريع) + `gaming_rooms/` (مطابقة للصورة المرفقة + `Dropdown` تسعير ديناميكي `PS4/PS5 Single/Multi` + `Prepaid` + `ركن الطلبات` + `ترحيل للصالة` + `نقل جلسة`) + `lounge_pos/` + `inventory_bom/` (15 أيقونة ذكية + خامات/وصفات/جرد/هالك) + `customers/` (جدول موحّد + كشف حساب PDF حقيقي) + `expenses_hr/` + `DocumentPrintService` (حراري عربي Raster + بون) | `flutter-crossplatform-rtl` | إغلاق دورة كافيه كاملة (`فتح غرفة → طلب قهوة بالجرام → ترحيل لصالة/آجل → تحصيل → طباعة`) + 0 تحذيرات RTL/Dark/Light |
| **Sprint 6 — لوحة الإدارة (9 تبويبات) + التقارير + الأرشيف (7 تبويبات)** | بناء `settings/` (موظفين/صلاحيات 3 مستويات مع `archive_tournaments` + مرتبات ومسحوبات + يومية/تقفيل وردية `Z-Report` + تقارير `PDF`/`Excel` + **9 مخططات BI بـ `fl_chart`** منها استعلام الصنف الواحد + سجل نشاط + هوية وتسعير الأجهزة + نظام/رؤية صفحات/أرشفة ذكية/نسخ واستعادة/ضبط مصنع `RESET` + اشتراكي وتعدد الأجهزة) + `archive/` (7 تبويبات + `Keyset Pagination` + `وضع الاطلاع فقط 🔒` لتعدد الفروع) | `flutter-crossplatform-rtl` | مطابقة 100% مع كل صف في `classico_v3_full_audit_checklist.md` + سرعة `< 200ms` على بيانات اختبارية (**10,000 فاتورة!**) |
| **Sprint 7 — البطولات + البوابة العامة + فحص الأذرع** | بناء `tournaments/` (`cup`/`league`/`groups_knockout` + إصلاح جميع الأخطاء الـ 21 + حكم اللقاء + `qr_flutter` أوفلاين + حسابات وأرشفة + تتويج `PDF`/`PNG`/WhatsApp) + `public_tournament_web/` (`Vue 3 + Vite` عبر `public_slug` آمن!) + `gamepad_tester/` (`win32_gamepad` + `gamepads` + `Hz` فعلي + خطوات أنالوج + Debounce + شهادة `PDF`/`PNG` بلا تداخل) | `flutter-crossplatform-rtl` *(للتطبيق)* و`web-design-guidelines` *(لبوابة الويب فقط)* | اختبار بطولة كاملة من التسجيل العام حتى التتويج + اختبار فحص ذراع حقيقي/محاكى + 0 أخطاء `flutter test` |
| **Sprint 8 — التحديثات السريعة + CI/CD + التنظيف النهائي** | بناء `UpdateService` (`GitHub Releases` + `latest.json` + `Range Resume` + `SHA-256` + `Pre-Update Snapshot` + تأجيل التثبيت لما بعد الوردية) + `.github/workflows/release.yml` (`Windows .exe` + `Android .apk --split-per-abi` بـ `Release Keystore` + `--obfuscate`) + `deploy-tournament-web.yml` + `supabase-keepalive.yml` + مسح كود ميت (`desloppify`) | `github-release-hygiene` ثم `desloppify` | إنتاج `EXE` و`APK` فعليين بـ `0` أخطاء + التحقق من عمل GitHub Actions + `flutter analyze` نظيف + حجم ملفات `≤ 400` سطر |
| **Sprint 9 — الترحيل الآمن من القديم والإطلاق الرسمي** | تصدير احتياطي كامل من `qhlxmdbvvqelgbyzpugt` (**قبل حذفه!**) → إنشاء مشروع Supabase الجديد النظيف على حساب Classico → تطبيق الـ Migrations → تشغيل `scripts/import_to_clean_supabase.mjs` → مطابقة **`0.00 ج`** (وإزالة الـ 4 دفعات المكررة) → إصدار مفاتيح `CP1` للمشتركين الـ 3 → التحويل والتحقق → **حذف المشروع القديم بعد التأكد التام** | `accounting-logic-guard` *(للمطابقة)* | فرق مالي **`0.00 ج`** + تسجيل دخول وتزامن `EXE` + `APK` حي على المشروع الجديد + إطلاق `v1.0.0` |

---

## 11. معايير الهندسة القصوى (صفر أخطاء، ملفات صغيرة، أنظمة موحدة، نسخ مضغوطة، وكاش ذكي)

### أ. بوابة الجودة الصارمة (Zero-Bug Discipline)
- **`analysis_options.yaml` متشدد:** `strict-casts`, `strict-inference`, `strict-raw-types` مع شرط **0 أخطاء / 0 تحذيرات** في CI قبل أي إصدار.
- **اختبارات وحدة إلزامية (`flutter test`):** تغطي حسابات القروش ووقت الغرف، توازن القيد المزدوج، خصم الوصفات بالجرام وWAC، كل مسارات ترحيل الفواتير والـ Reversal، مصفوفة صلاحيات RBAC، مفاتيح `Ed25519`، جميع أوضاع البطولات (`cup`/`league`/`groups_knockout` + `bye` + `tombstones`)، وطابور المزامنة (`idempotency` + `coalescing` + `retry`).
- **إغلاق كل خطأ موثق في `classico_v3_full_audit_checklist.md` (الأقسام 11–16)** مقابل اختبار تلقائي يضمن عدم تكراره أبداً!
- **حاجز أخطاء عام + Logger محلي متدوّر** (`≤ 5 MB`, `14` يوماً) بدون تسريب بيانات شخصية أو مفاتيح.

### ب. سقف حجم الملفات والأنظمة الموحدة
- **سقف صارم لكل ملف كود:** **`≤ 350–400 سطر`** (باستثناء الملفات المولّدة آلياً `*.g.dart`) — مع فحص تلقائي في GitHub Actions ينبّه/يوقف أي ملف يتجاوز الحد! *(مقارنة بـ `TournamentsView.vue` = 5,301 سطراً، `GamepadView.vue` = 3,628، `SettingsView.vue` = 2,016، و`server.js` = 1,885 قديماً).*
- **6 أنظمة مركزية موحدة (صفر تكرار منطق):**
  1. `PostingService` + `Money` (قروش صحيحة): **مصدر الحقيقة الوحيد** لكل حساب (الوردية، التقارير، الـ BI، العملاء، المرتبات، البطولات).
  2. `InvoiceTransferService`: محرك موحّد لكل ترحيل (`غرفة ↔ غرفة ↔ صالة ↔ عميل آجل`).
  3. `AccessControlService`: بوابة موحدة تجمع (الترخيص + صلاحية الجهاز الفرعي + صلاحية الموظف + إظهار/إخفاء الصفحات).
  4. `QueuedDialogService` + `ToastService` (UUID): طابور حوارات موحد مع مقترحات `autocomplete` وتجاهل، داعم للوضعين الفاتح والداكن.
  5. `DocumentPrintService`: محرك موحد (حراري 58/80mm عربي Raster، بون مطبخ، A4 PDF B&W، بطاقة PNG، Excel في `Isolate`).
  6. `AppTokens`: ألوان Dark/Light، خط `Cairo` محلي، وتكبير/تصغير الخط (`textScaler 80–120%`).

### ج. الأداء الفائق مع عشرات الآلاف من الفواتير والمستخدمين
- **Keyset Cursor Pagination** (`WHERE (created_at, id) < (?, ?) LIMIT 50`) في الأرشيف وسجل النشاط ودفاتر العملاء — سرعة ثابتة حتى عند **100,000+ فاتورة** (بدون `OFFSET` البطيء!).
- **جدول تجميع يومي مسبق (`daily_financial_summaries`)**: يُحدّث داخل نفس المعاملة، فتقرأ مخططات الـ BI لسنة كاملة **365 صفاً فقط (`< 5 ms`)** بدلاً من مسح عشرات الآلاف من الفواتير!
- **فهارس تغطية ومركّبة (`Composite & Partial Indexes`)** في كل من Drift/SQLite وPostgreSQL على جميع أعمدة الربط والفلترة والتاريخ.
- عزل PDF/Excel/الضغط/التقارير الثقيلة داخل **`Isolate.run`** مع SQLite `WAL` mode.

### د. نظام النسخ الاحتياطي المضغوط والدوري (Local GFS + Cloud Smart Pruning)
- **صيغة مضغوطة ومؤمّنة:** **Gzip `.cbk.gz`** (تقلّص الحجم بنسبة **~85–92%** مقارنة بـ JSON الخام!) + بصمة تحقق **`SHA-256`** + **`schema_version`** + خيار تشفير **`AES-256-GCM`**.
- **النسخ المحلي الذكي (سياسة التدوير `GFS — Grandfather-Father-Son`):**
  - **لقطة أمان إجبارية** قبل أي عملية حساسة (Migration / استيراد / استعادة / إعادة ضبط / تقفيل وردية).
  - **كل ساعة:** الاحتفاظ بآخر **24 نسخة** *(تُتخطى تلقائياً إذا لم يتغير `content_hash`!)*.
  - **يومي:** آخر **30 يوماً** | **شهري:** آخر **12 شهراً**.
  - **فحص سلامة تلقائي + استرداد ذاتي** من أحدث نسخة صالحة عند تلف ملف القاعدة المحلي!
- **النسخ السحابي الموفّر للباقة:**
  - رفع مضغوط **مرة يومياً (أو عند تقفيل الوردية)** **فقط إذا تغيّر `content_hash`** وكان `operational_records > 0` (يمنع الكتابة الفارغة!).
  - يُحفظ في **Private Storage Bucket** (وليس داخل عمود JSONB يضخم Postgres!) بسياسة تدوير: آخر **7 يومية + 4 أسبوعية + 3 شهرية** (~`2–5 MB` فقط لكل كافيه لسنوات!).
  - قبل تطبيق أي استعادة: فحص `SHA-256` + اختبار فك الضغط + أخذ لقطة تراجع محلية تلقائياً!

### هـ. نظام تنظيف الكاش الذكي (`SmartCacheCleaner`)
- **آمن 100% — لا يمس أي بيانات عملاء أو فواتير أو عمليات أوفلاين معلّقة أو جلسة دخول أو ترخيص أو ثيم!**
- يعرض **معاينة بالميجابايت قبل/بعد** التنظيف:
  1. تنظيف كاش الصور والمصغرات غير المستخدمة (LRU بحد أقصى **`50 MB`**).
  2. حذف ملفات PDF/PNG/Excel المؤقتة الأقدم من **24 ساعة**.
  3. تحسين القاعدة: **`PRAGMA wal_checkpoint(TRUNCATE)`** + **`PRAGMA optimize`** + **`VACUUM` مشروط** فقط إذا تجاوز الفراغ **`20%`**.
  4. تنظيف سجلات `sync_outbox` **المرفوعة فعلاً (`synced`)** الأقدم من **7 أيام** فقط (لا يقرب `pending` أو `failed` أو `needs_review`!).
  5. تدوير ملفات السجل التشخيصي (`> 5 MB` أو `> 14 يوماً`).
- يعمل تلقائياً بخفة في الخلفية عند الإقلاع/الخمول (بدون تجميد الواجهة) + زر تنظيف يدوي في الإعدادات.

### و. نظام التحديثات السريع وفروقات التحديث (`UpdateService` — Delta + Safe Rollout)
- **توفير 100% من باقة Supabase:** الفحص يقرأ **`latest.json` مباشرة من GitHub Releases** (مرة عند الإقلاع + كل **6 ساعات** + فحص يدوي في الإعدادات).
- **مسار الإصدار `v1.0` (مجاني 100% ومستقر):**
  - **Windows `.exe`:** تنزيل مثبّت `Inno Setup 6` (`~15–30 MB`) مع استئناف عند انقطاع النت (**`HTTP Range Resume`**) وتثبيت صامت **`/SILENT`** يحفظ `AppData` وقاعدة البيانات.
  - **Android `.apk`:** بناء **`--split-per-abi`** (`arm64-v8a` فقط `~22–30 MB`) + تنزيل داخل التطبيق مع `Range Resume` + فتح التثبيت بضغطة (**`open_filex`**).
  - **توحيد مفتاح توقيع أندرويد (`Release Keystore`)** داخل GitHub Secrets لضمان قبول التحديث فوق النسخة المثبتة **بدون حذف بيانات المستخدم!**
- **ترقية فرق التحديث (`v1.1` — Delta / Patch Updates):**
  - **Windows:** **`hdiffpatch` / `bsdiff`** (أو `Velopack`) لتنزيل **ملف الفرق الثنائي فقط (`~1–5 MB`)** ودمجه محلياً مع النسخة القديمة (مع Fallback تلقائي للتنزيل الكامل إن تغيّر المحرك).
  - **Android:** **خيار `Shorebird` (Flutter Code Push)** لإرسال فرق كود Dart فقط (`~100 KB – 2 MB`) يطبَّق فور إعادة الفتح بدون إعادة تثبيت APK *(أو `hdiffpatch` محلياً مجاناً `~2–6 MB` لنفس الـ Keystore)*.
- **قواعد الأمان وعدم تعطيل الكافيه:**
  - **ممنوع التثبيت القسري أثناء وجود جلسات بلايستيشن نشطة أو بيع جاري** — يظهر شريط هادئ بخيارين: **`تثبيت الآن`** أو **`تأجيل لما بعد الوردية`**.
  - **تحقق إلزامي ببصمة `SHA-256`** قبل تشغيل أي تحديث.
  - **لقطة أمان تلقائية (`Pre-Update Snapshot`)** عبر `BackupEngine` قبل تطبيق التحديث + `Drift Migration` آمن عند الفتح.
  - دعم **`min_supported_version`** (`Force Update` اختياري للحالات الأمنية الحرجة فقط).

---

## 12. تصميم الواجهات والهوية البصرية (الوضع الليلي والنهاري + لمسات جمالية وأيقونات حديثة)

### أ. نظام الألوان والتباين الدقيق في كلا الوضعين (`AppTokens`)

| العنصر | الوضع الليلي (`Gaming Lounge Dark` — الافتراضي) | الوضع النهاري (`Daylight Studio Light` — عالي التباين) |
| :--- | :--- | :--- |
| **الخلفية الأساسية** | `#0B1120` *(كحلي ليلي عميق مريح لساعات العمل الطويلة)* | `#F1F5F9` *(رمادي ثلجي نقي)* |
| **سطح البطاقات** | `#111827` / `#1A2332` مع حد علوي ناعم `1px` | `#FFFFFF` مع ظل خفيف ناعم `rgba(15,23,42,0.06)` |
| **رأس الجداول والأشرطة** | `#151E2E` | `#E2E8F0` |
| **لون الهوية الأساسي** | `#06B6D4` / `#22D3EE` *(توهج خفيف مدروس فقط على العنصر النشط)* | `#0E7490` / `#155E75` *(تباين WCAG AA ممتاز — صفر نصوص باهتة!)* |
| **الألوان الدلالية** | نجاح `#10B981` · تحذير `#F59E0B` · خطر `#EF4444` · بنفسجي `#8B5CF6` | نجاح `#059669` · تحذير `#B45309` · خطر `#DC2626` · بنفسجي `#6D28D9` |
| **النصوص والحدود** | نص `#F8FAFC` / ثانوي `#94A3B8` / حد `rgba(148,163,184,0.16)` | نص `#0F172A` / ثانوي `#475569` / حد `rgba(15,23,42,0.10)` |

> **قاعدة إلزامية:** ممنوع استخدام ألوان ثابتة (`Colors.white`/`Colors.black`) داخل الشاشات؛ كل لون يُقرأ من `AppTokens` حتى يكون **كل Dialog، Splash، Login، Lock Screen، Dropdown، ومخطط `fl_chart`** متناسقاً 100% في كلا الوضعين الليلي والنهاري!

### ب. الأيقونات الجذابة واللمسات الجمالية الهادئة (Modern Polish & Micro-Interactions)
- **أيقونات Vector فخمة وموحدة (`phosphor_flutter` — `MIT` + `flutter_svg`):** استبدال الإيموجي المتباين بين Windows وAndroid بعائلة أيقونات واحدة بـ **6 أوزان** (العنصر غير النشط = **`Regular`**، العنصر/التبويب/الغرفة النشطة = **`Duotone`** أو **`Fill`** داخل `Icon Badge` ناعم ملوّن!)، مع أيقونات SVG مخصصة لـ `PS4/PS5`، `بلياردو`، `تنس طاولة`، `قهوة/شاي/شيشة`، `الكأس/البطولة`، و`ذراع التحكم`.
- **اللمسات الجمالية المدروسة (فخامة تجارية بلا بهرجة أو إرهاق للرام):**
  - انتقالات سلسة وخفيفة (`180–220ms easeOutCubic`) عند فتح النوافذ وتبديل التبويبات والوضع الليلي/النهاري.
  - **تمييز بصري فوري لحالة الغرف:** حد جانبي متوهج بنعومة + شارة نابضة للأجهزة التي تبقى لها **`< 5 دقائق`** (أصفر/كهرماني) أو الجلسات الطويلة المنسية (`> 12 ساعة`).
  - **حالات فراغ أنيقة (`Empty States`):** أيقونة كبيرة لطيفة + وصف واضح + زر إجراء مباشر بدلاً من الجداول الفارغة الميتة.
  - **هياكل تحميل (`Shimmer Skeletons`)** ناعمة عند فتح التقارير الثقيلة (بدون شاشات بيضاء أو سوداء فجائية!).
  - **تفاصيل سطح المكتب:** `Hover` و`Focus` واضحة، شريط تمرير رفيع متناسق مع الثيم، قائمة كليك يمين، وتحديث تلقائي لألوان شريط عنوان Windows مع الثيم.
- **الخط والأرقام وRTL:**
  - خط **`Cairo`** (`400 / 600 / 700 / 800`) مضمّن محلياً أوفلاين + **`FontFeature.tabularFigures()`** على جميع المبالغ والعدادات والتواريخ + تكبير/تصغير **`80%–120%`** (`textScaler`).
  - التزام كامل بـ `EdgeInsetsDirectional` و`AlignmentDirectional`، وعزل الأرقام/الهواتف/`CP-WIN-...`/`CP1...`/الروابط بـ `LTR`، وإبقاء **عارض ذراع البلايستيشن `LTR`**.

### ج. **الفصل التام 100% بين واجهة Windows (`.exe`) وواجهة Android (`.apk`)**
> **مبدأ معماري غير قابل للتنازل:** يشترك التطبيقان في **100% من المنطق والمحاسبة والمخزون والمزامنة والأمان** (`core/` + `domain/` + `data/` + `controllers/`)، لكنهما **منفصلان كلياً (`0% مشاركة كود واجهة!`)** في المظهر والتنسيق وطريقة العرض والتنقل:

| الجانب البصري | **`Windows Desktop (.exe)`** (`presentation/desktop/`) | **`Android Mobile (.apk)`** (`presentation/mobile/`) |
| :--- | :--- | :--- |
| **نظام التصميم والتوكنز** | **`DesktopDesignSystem`** (`desktop_tokens.dart`) — كثافة عالية مريحة للماوس (`36–40px` صفوف، خطوط مركّزة، حواف حادة أنيقة `8–10px`) | **`MobileDesignSystem`** (`mobile_tokens.dart`) — لمس رحب بيد واحدة (`≥ 48–56dp` أزرار، بطاقات مريحة، حواف ناعمة `14–16px`) |
| **هيكل التنقل** | شريط تنقل علوي حديث بالصفحات الـ **8** المألوفة + **شريط حالة سفلي (`Status Bar`)** + **`Ctrl+K` Command Palette** + اختصارات `F1–F12` | **`Bottom Navigation Bar`** (5 أقسام رئيسية) + قائمة `المزيد` + **`Bottom Sheets`** انسيابية مع احترام `SafeArea` ولوحة المفاتيح (`viewInsets`) |
| **عرض الغرف والطلبات** | مطابق للصورة المرفقة: جدول كثيف `data_table_2` يمين + لوحة `إعدادات الجهاز` و`Dropdown` التسعير و`ركن الطلبات` يسار + أزرار `+ PlayStation`/`+ ترابيزة`/`أخرى`/`البطولات` | بطاقات غرف كبيرة بألوان الحالة + عدّاد ضخم واضح + 3 أزرار لمس مباشرة (`+ طلب` · `إيقاف وحساب` · `ترحيل`) |
| **التفاعل والنوافذ** | `Hover` · `Focus` · كليك يمين `Context Menu` · `Modal Dialogs` بعرض مثالي · شريط تمرير رفيع · `window_manager` (تأكيد قبل الإغلاق لو فيه جلسات شغالة!) | سحب للتحديث `Pull-to-Refresh` · `Swipe` إجراءات سريعة · `Full/Half Bottom Sheets` · اهتزاز لمسي خفيف `HapticFeedback` |
| **الاختيار التلقائي عند الإقلاع** | يُحسم في نقطة واحدة فقط (`app_shell_router.dart`: على `Platform.isWindows` يحمّل `DesktopApp` فقط، وعلى `Platform.isAndroid` يحمّل `MobileApp` فقط!) | نفسه |
| **حظر مكتبات UI متداخلة** | **`Material 3` أساس واحد + مجموعتَي Widgets مستقلتين** *(ممنوع خلط `fluent_ui` أو `getx` أو `lottie` أو `font_awesome`!)* | نفسه |

- **الطباعة vs المشاركة الاجتماعية:**
  - فواتير حرارية **`58/80mm`** وتقارير **`A4 PDF`** وشهادات الفحص القابلة للطباعة: **أبيض وأسود حاد 100%** (صفر خلفيات داكنة تهدر الحبر!).
  - بطاقات المشاركة الاجتماعية **`PNG`** (تتويج البطولة / شهادة الذراع): تصميم **داكن ذهبي فاخر** عبر `RepaintBoundary` بدون أي تداخل نصوص.
- **ملاحظة فحص Sprint 0:** التحقق المبكر من توافق **Visual Studio 2019 BuildTools** مع Flutter `3.47.9` (أو الترقية لـ VS 2022 BuildTools إن طُلبت أداة أحدث)، وإجراء فحص إمكانية الوصول والتباين عبر **`flutter_a11y_agent`** واختبارات `Golden` للوضعين الليلي والنهاري على مقاسَي `1280×720` و`390×844`!

---

## 13. ميثاق منع الهلوسة والخروج عن النص (`Anti-Hallucination & Scope-Lock Protocol`)

يُكتب هذا الميثاق حرفياً في ملف **`AGENTS.md`** داخل جذر `Classico Pro/` ويُطبَّق بصرامة في كل Sprint:

1. **التحقق من التوثيق الحقيقي قبل الكتابة:** قبل استدعاء أي API لحزمة جديدة (`Riverpod 3`، `Drift`، `go_router 18`، `window_manager 0.6`، `gamepads`، `win32_gamepad`، `esc_pos_utils_plus`)، **يُرجَع للتوثيق الرسمي عبر `Context7` أو `pub.dev`** — **ممنوع تخمين أسماء دوال أو نسخ أنماط قديمة مثل `StateNotifier` من Riverpod v2!**
2. **المصدر الواحد للحقيقة (`Single Source of Truth`):**
   - أي ميزة تُبنى يجب أن تكون مدرجة في `classico_v3_full_audit_checklist.md` أو `classico_pro_master_plan.md` — **ممنوع اختراع صفحات أو حقول لم يطلبها المستخدم أو حذف ميزة قائمة بدون موافقة صريحة!**
   - مطابقة `1:1` بين أسماء الجداول والأعمدة في `supabase/migrations/` و`Drift`!
3. **قفل نطاق السبرنت (`Strict Sprint Boundary`):** يُعدّل فقط ما يخص الـ Sprint الحالي؛ لا إعادة هيكلة جانبية أو تغييرات غير مطلوبة أثناء تنفيذ Sprint آخر.
4. **ممنوع الكود الوهمي (`Zero Placeholders / Zero Fakes`):** ممنوع أزرار تعمل Toast وهمي (مثل `printStatement` القديم!)، أو بيانات هاردوير محاكاة (مثل `Voltage/SOIC` القديم!)، أو `TODO` منسي، أو `catch (_) {}` فارغ يخفي الأخطاء.
5. **بوابة الأدلة الرقمية قبل إغلاق أي مهمة (`Evidence-Before-Claims`):** لا يُقال "تم" إلا بعد تشغيل **`flutter analyze`** + **`flutter test`** + **`check_line_limits`** ورؤية ناتج حقيقي خالٍ من الأخطاء.
6. **سقف الملفات الصارم (`≤ 400 سطر`):** أي ملف يتجه لتجاوز `350` سطراً يُقسّم فوراً وفق `safe-modular-refactor` قبل إضافة ميزات جديدة.
7. **عدم خلط المشاريع أو الحسابات (`Account Isolation Guard`):** **`supabase_mcp` المتصل حالياً يخص `CountMarble` فقط!** ممنوع منعاً باتاً تشغيل أي `apply_migration` / `execute_sql` / `deploy_edge_function` عبر MCP لـ `Classico Pro`!
8. **عدم افتراض أسعار/أسرار/نصوص مفقودة:** تُطلب أي قيمة حساسة أو غير مؤكدة مباشرة من المستخدم وتُمرَّر عبر `--dart-define` / `.env` / GitHub Secrets فقط.
9. **قواعد `Karpathy` الأربع المدمجة في `AGENTS.md` (أعلى المبادئ انتشاراً على GitHub):** (أ) فكّر قبل أن تكتب الكود، (ب) اختر الحل الأبسط دائماً بدون تعقيد مبالغ فيه، (ج) عدّل فقط الملفات المطلوبة في الـ Sprint الحالي، (د) اربط كل تعديل باختبار/فحص قابل للتحقق.

### مراجع مفتوحة المصدر معتمدة للاستلهام الهندسي فقط (دون استيراد تبعيات متعارضة!)
- **أنماط `Drift + Supabase` أوفلاين:** `Mr-Pepe/syncable` *(مرجع معماري فقط — نحتفظ بمحركنا `SyncQueueEngine` حتى لا نقفّل المشروع على مكتبة خارجية).*
- **تجربة الكافيه والمطعم والطباعة الحرارية في Flutter:** `evan361425/flutter-pos-system` و`SuruchBoss/PaynEat`.
- **تحديثات الفروقات السريعة على Windows (`v1.1`):** `velopack/velopack` *(Rust، ~2.6k+ نجوم، `zstd` delta patches)* و`sisong/HDiffPatch`.
- **مكافحة تضخم السياق وتتبّع المعمارية:** `Karpathy-inspired Guidelines` + `Graphify` *(فهرسة AST محلية لاحقاً لو كبر المستودع)* + `sqlite` MCP *(اختياري لفحص قاعدة Drift المحلية أثناء التشخيص فقط)*.

---

## 14. مصفوفة الأدوات والإضافات بدون تداخل أو تعارض (`Conflict-Free Tooling Matrix`)

### أ. الأدوات المتوفرة vs المطلوب إضافتها

| القسم / الوظيفة | الأداة المعتمدة (واحدة فقط!) | الحالة | التوضيح |
| :--- | :--- | :---: | :--- |
| **التوثيق الحي ومنع الهلوسة** | **`Context7`** *(Plugin)* | ✅ مُضاف | يجلب توثيق الحزم المحدث بإصداره الفعلي |
| **دعم Dart & Flutter الرسمي** | **`Dart and Flutter`** *(Plugin + Dart MCP)* | ✅ مُضاف | مهارات وقواعد وتحليل Dart الرسمي |
| **الانضباط الهندسي والاختبارات** | **`Superpowers`** *(Plugin)* | ✅ مُضاف | يفرض TDD والتخطيط والتحقق قبل الإغلاق |
| **فحص الأمان والجودة العميق** | **`SonarQube`** *(Plugin)* | ✅ مُضاف | كشف الثغرات والأسرار المسرّبة عند بوابات المراحل الكبرى (Sprint 2/4/8) |
| **إضافات Supabase & GitHub** | **`Supabase`** *(Plugin)* + `git` / `gh` CLI | ✅ مُضاف | SQL/Migrations *(تنبيه: MCP مربوط بـ CountMarble فقط!)* + مستودع `Classico-Pro-v4` |
| **SDK البناء المحلي** | Flutter `3.47.9`, Dart `3.13.7`, Android SDK (`D:\Android\Sdk`), JDK 17, MSVC 2019 | ✅ مثبّت | جاهز لبناء Windows & Android |
| **مثبّت Windows `.exe`** | **`Inno Setup 6`** | ⬜ يُثبّت في Sprint 0 | لبناء `Classico-Pro-Setup.exe` احترافي |
| **إدارة migrations وEdge Functions** | **`Supabase CLI`** | ⬜ يُثبّت في Sprint 0 | للنشر الحصري على مشروع **Classico الجديد** فقط |
| **Git & Releases & CI** | `git`, `gh` CLI, **`github-release-hygiene`** | ✅ مثبّت | مستودع `Classico-Pro-v4` + GitHub Actions |
| **قاعدة البيانات المحلية** | **`drift` + `sqlite3_flutter_libs`** *(+ `drift_dev` فقط!)* | ⬜ يُضاف في `pubspec` | type-safe + streams + WAL |
| **إدارة الحالة والتوجيه** | **`flutter_riverpod` (v3 يدوي بدون codegen)** + **`go_router`** | ⬜ يُضاف في `pubspec` | سريع وخالٍ من تعارضات `build_runner` |
| **الأيقونات الموحّدة** | **`phosphor_flutter`** (`Duotone`/`Fill`/`Regular` — `MIT`) + **`flutter_svg`** | ⬜ يُضاف في `pubspec` | بديل فخم وموحد للإيموجي |
| **الطباعة والـ PDF والـ Excel** | **`pdf` + `printing`** + **`esc_pos_utils_plus`** *(مع rasterizer خاص بنا)* + **`excel`** | ⬜ يُضاف في `pubspec` | أبيض/أسود حاد + حراري عربي + Excel |
| **فحص الأذرع** | **`gamepads`** *(Windows + Android)* + **`win32_gamepad`** *(بطارية XInput ويندوز فقط)* | ⬜ يُضاف في `pubspec` | قراءات حقيقية + Rumble |
| **الرسوم والـ QR والتخزين الآمن** | **`fl_chart`**, **`qr_flutter`**, **`flutter_secure_storage`**, **`cryptography`**, **`window_manager`**, **`data_table_2`**, **`flutter_animate`**, **`image`** | ⬜ يُضاف في `pubspec` | بدون CDN أو اعتماد على الإنترنت |
| **تجهيز الهوية والاختبارات البصرية** | **`flutter_launcher_icons`**, **`flutter_native_splash`**, **`flutter_a11y_agent`** + `Golden` tests | ⬜ `dev_deps` / ✅ متاح | أيقونات وSplash وتباين Dark/Light على `1280×720` و`390×844` |

### ب. 10 تعارضات محتملة ممنوع الوقوع فيها (تم رصدها مسبقاً!)

| # | التعارض المحتمل | القرار القاطع لمنع التعارض |
| :---: | :--- | :--- |
| 1 | `drift` مع `sqflite` / `sqflite_common_ffi` | **`drift` فقط** — ممنوع إضافة `sqflite` لمنع تضخم ملفات SQLite وتضارب رموز FFI |
| 2 | تكديس عدة حزم طباعة حرارية (`srag_printer` + `unified_esc_pos_printer` + `esc_pos_utils_plus`) | **`pdf`/`printing` + `esc_pos_utils_plus` مع rasterizer خفيف خاص بنا فقط** — يمنع تعارض إصدارات `image` |
| 3 | عدة مولّدات `build_runner` (`riverpod_generator` + `go_router_builder` + `drift_dev`) | **`drift_dev` فقط** — Riverpod v3 و`go_router` يدويان لمنع جحيم تعارض `analyzer` وبطء البناء |
| 4 | نسخ كود `StateNotifier` من `CountMarble` (Riverpod v2) إلى Riverpod v3 | استخدام **`Notifier` / `AsyncNotifier`** المتوافق مع Riverpod v3 وفق توثيق `Context7` |
| 5 | `flutter_image_compress` مع `image` على ويندوز | **`image` داخل `Isolate.run`** كمحرك أساسي متعدد المنصات؛ وفقط `flutter_image_compress` على Android لو احتجنا WebP encode أصلي |
| 6 | خلط مهارات الأمان والواجهات في نفس المهمة | **مهارة أساسية واحدة لكل Sprint** كما هو محدد في الجدول أعلاه؛ `web-design-guidelines` لبوابة Vue فقط، و`flutter-crossplatform-rtl` لتطبيق Flutter فقط! |
| 7 | استخدام `supabase_mcp` المتصل بحساب `CountMarble` | **محظور تماماً!** كل شغل Classico عبر ملفات `supabase/migrations/` محلياً + **`supabase CLI`** المرتبط حصراً بالمشروع الجديد |
| 8 | خلط أيقونات `font_awesome` / `ionicons` / إيموجي النظام | **`phosphor_flutter` + `flutter_svg` الموحّد فقط** |
| 9 | تداخل آلية دخول الكاشير المحلي مع جلسة Supabase Auth للأجهزة | **`device-exchange-token` Edge Function:** يتحقق من مفتاح `CP1` أو `linked_device_grants` ويُصدر `JWT` موقعاً (`tenant_id`/`device_id`/`role`) للجهاز تلقائياً — بينما يبقى الكاشير يدخل باسم مستخدم/PIN بضغطة واحدة! |
| 10 | تكرار الفحص البطيء بين **`SonarQube`** و**`flutter analyze`** أو استخدام `Superpowers` مع تداخل مهاراتنا | **`flutter analyze`** السريع بعد كل تعديل؛ **`SonarQube`** للفحص الأمني/الجودة العميق عند إغلاق `Sprint 2 / 4 / 8` فقط؛ ومهارة واحدة أساسية لكل مرحلة! |

---

## 15. القرارات المعتمدة والخطوة التالية لبدء `Sprint 0`

### ✅ تم الاعتماد بالكامل (الخطة مكتملة وخالية من أي تعارض)
- **مستودع GitHub جديد:** **`Classico-Pro-v4`** (المستودع الحالي `Classico-Pro` يبقى سليماً).
- **حساب وقاعدة بيانات Supabase:** مشروع جديد نظيف على حساب Classico المنفصل (صفر لمس لـ `CountMarble`)، مع تصدير كامل لداتا المستخدمين ومطابقة `0.00 ج` قبل حذف المشروع القديم.
- **نظام البورتال ومفاتيح التفعيل:** مطابق لـ `CountMarble` (`CP-WIN/AND-...` + `CP1.payload.signature` + `keygen_portal/` المحلي + `portal-replace-serial` + `linked_device_grants`).
- **تسعير الغرف:** نفس معادلة كلاسيكو الحالية + `device_pricing_types` ديناميكي (`PS4/PS5 Single/Multi` + أنواع مخصصة) مع Dropdown فوق `سعر الساعة`.
- **بوابة البطولات العامة (`/tournaments/register`):** كما هي حالياً (`Vue 3 + Vite` على GitHub Pages داخل `public_tournament_web/`) مربوطة بـ `public_slug` آمن.
- **تصنيف النظام والتحديثات والهوية:** `Vertical POS + Light ERP` + تحديثات سريعة (`GitHub Releases` + `Range Resume` + `SHA-256` ثم `Delta`) + وضع ليلي ونهاري دقيق مع **`phosphor_flutter` (`Duotone`/`Fill`/`Regular`)** وفصل تام 100% بين واجهة `EXE` وواجهة `APK` + سقف `≤400 سطر` + `SyncQueueEngine` + `BackupEngine (.cbk.gz)` + `SmartCacheCleaner`.
- **جميع إضافات Antigravity المطلوبة مثبّتة وجاهزة:** `Dart and Flutter` + `Context7` + `Supabase` + `Superpowers` + `SonarQube`.

### ⏳ الخطوة الوحيدة المتبقية لبدء التنفيذ
- موافقتك على تثبيت **`Inno Setup 6`** و**`Supabase CLI`** محلياً والبدء فوراً في **`Sprint 0`** داخل `C:\Users\Ayman\Desktop\Classico Pro`!
