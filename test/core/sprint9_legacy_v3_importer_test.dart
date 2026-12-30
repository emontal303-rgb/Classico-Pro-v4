import 'dart:convert';
import 'dart:io';

import 'package:classico_pro/core/backup/backup_engine.dart';
import 'package:classico_pro/core/backup/legacy_v3_importer.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/security/auth_lock_controller.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('LegacyV3Importer imports V3 JSON with 0.00 EGP diff, dedupe, PBKDF2 & logo extract', () async {
    final Directory tmp =
        await Directory.systemTemp.createTemp('cp_v3_import_test_');
    addTearDown(() async {
      if (tmp.existsSync()) await tmp.delete(recursive: true);
    });

    final AppDatabase db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final BackupEngine backupEngine = BackupEngine(
      db: db,
      backupRootDir: Directory(p.join(tmp.path, 'backups')),
    );
    final LegacyV3Importer importer = LegacyV3Importer(
      db: db,
      backupEngine: backupEngine,
      brandingRootDir: tmp,
    );

    // 1x1 JPEG magic bytes disguised under mislabelled PNG data URL
    final String fakeJpegDataUrl =
        'data:image/png;base64,${base64Encode(<int>[0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10])}';

    final Map<String, Object?> legacy = <String, Object?>{
      'classico_app_settings': <String, Object?>{
        'appName': 'Test Arena',
        'appLogo': fakeJpegDataUrl,
        'pageVisibility': <String>[],
      },
      'classico_users': <String, Object?>{
        'admin': <String, Object?>{
          'id': 'u1',
          'username': 'admin',
          'password': 'LegacyAdminPassword!',
          'role': 'manager',
          'salaryAmount': 0,
        },
        'ali': <String, Object?>{
          'id': 'u2',
          'username': 'ali',
          'password': 'CashierPass123',
          'role': 'staff',
          'salaryAmount': 3000,
        },
      },
      'classico_menu': <Object?>[
        <String, Object?>{'id': 'm1', 'name': 'قهوة تركي', 'price': 25.5},
      ],
      'classico_devices': <Object?>[
        <String, Object?>{
          'id': 'd1',
          'name': 'PS5 #1',
          'status': 'running',
          'hourPrice': 60,
          'startTime': '2026-12-30T10:00:00.000Z',
          'prepaidSeconds': 0,
          'usedTimeSeconds': 0,
          'orders': <Object?>[
            <String, Object?>{
              'itemId': 'm1',
              'name': 'قهوة تركي',
              'price': 25.5,
              'qty': 2,
              'total': 51,
            },
          ],
        },
      ],
      'classico_history': <Object?>[
        <String, Object?>{
          'deviceName': 'Old Deleted PS4',
          'startTime': '2026-12-29T10:00:00.000Z',
          'endTime': '2026-12-29T11:00:00.000Z',
          'usedTimeSeconds': 3600,
          'hourPrice': 40,
          'timeCost': 40,
          'ordersCost': 0,
          'totalCost': 40,
          'processedBy': 'ali',
          'orders': <Object?>[],
        },
      ],
      'classico_lounge_invoices': <Object?>[],
      'classico_lounge_history': <Object?>[
        <String, Object?>{
          'name': 'طاولة 1',
          'startTime': '2026-12-29T12:00:00.000Z',
          'endTime': '2026-12-29T12:30:00.000Z',
          'total': 51,
          'paymentType': 'cash',
          'processedBy': 'ali',
          'orders': <Object?>[
            <String, Object?>{'itemId': 'm1', 'name': 'قهوة تركي', 'price': 25.5, 'qty': 2, 'total': 51},
          ],
        },
      ],
      'classico_customers': <Object?>[
        <String, Object?>{
          'id': 'c1',
          'name': 'أحمد',
          'ledger': <Object?>[
            <String, Object?>{'id': 'e1', 'type': 'debt', 'amount': 200, 'timestamp': '2026-12-28T10:00:00.000Z', 'note': 'آجل'},
            <String, Object?>{'id': 'e2', 'type': 'payment', 'amount': 75.5, 'timestamp': '2026-12-29T10:00:00.000Z', 'note': 'سداد'},
          ],
        },
      ],
      'classico_archived_customers': <Object?>[
        <String, Object?>{
          'id': 'arch1',
          'originalCustomerId': 'c1',
          'name': 'أحمد',
          'ledger': <Object?>[
            <String, Object?>{'id': 'e1', 'type': 'debt', 'amount': 200, 'timestamp': '2026-12-28T10:00:00.000Z', 'note': 'آجل'},
            <String, Object?>{'id': 'e2', 'type': 'payment', 'amount': 75.5, 'timestamp': '2026-12-29T10:00:00.000Z', 'note': 'سداد'},
          ],
        },
      ],
      'classico_expenses': <Object?>[
        <String, Object?>{'id': 999, 'amount': 130, 'category': 'نثرية', 'timestamp': '2026-12-30T09:00:00.000Z', 'processedBy': 'admin'},
      ],
      'classico_archived_expenses': <Object?>[
        <String, Object?>{'id': 999, 'amount': 130, 'category': 'نثرية', 'timestamp': '2026-12-30T09:00:00.000Z', 'processedBy': 'admin'},
      ],
      'classico_archived_salaries': <Object?>[
        <String, Object?>{'username': 'deleted_staff', 'amount': 500, 'type': 'salary_withdrawal', 'timestamp': '2026-12-29T15:00:00.000Z', 'processedBy': 'admin'},
      ],
      'classico_activity_log': <Object?>[],
    };

    final File srcFile = File(p.join(tmp.path, 'database.json'));
    await srcFile.writeAsString(jsonEncode(legacy), encoding: utf8);

    final report = await importer.importFromFile(
      file: srcFile,
      targetSerial: 'CP-WIN-TEST-0001-0001',
      pbkdf2Iterations: 1000,
    );

    expect(report.ok, isTrue);
    expect(report.discrepancyPiasters, 0);
    expect(report.customerNetBalancePiasters, 12450); // 200.00 - 75.50
    expect(report.duplicatePaymentsRemoved, 1);
    expect(report.duplicateDebtsRemoved, 1);
    expect(report.duplicateExpensesRemoved, 1);
    expect(report.expensesCount, 1);
    expect(report.expensesTotalPiasters, 13000);
    expect(report.salariesTotalPiasters, 50000);

    // Verify PBKDF2 password hashing & zero plaintext
    final UserRow adminRow = await (db.select(db.users)
          ..where(($UsersTable t) => t.username.equals('admin')))
        .getSingle();
    expect(adminRow.passwordHash.startsWith(r'pbkdf2_sha256$'), isTrue);
    expect(
      await SecretHasher.verifySecret('LegacyAdminPassword!', adminRow.passwordHash),
      isTrue,
    );

    // Verify zero Base64 inside SQLite & extracted JPEG magic bytes
    final TenantRow tenantRow = await db.select(db.tenants).getSingle();
    expect(tenantRow.logoObjectKey, endsWith('brand_logo.jpg'));
    expect(tenantRow.settingsJson.contains('data:image/'), isFalse);
    expect(File(p.join(tmp.path, 'branding', 'brand_logo.jpg')).existsSync(), isTrue);

    // Verify every single journal entry sums strictly to 0
    final QueryRow sumCheck = await db
        .customSelect(
          'SELECT COUNT(*) AS bad FROM ('
          '  SELECT journal_entry_id, SUM(amount_piasters) AS s '
          '  FROM journal_lines GROUP BY journal_entry_id HAVING s <> 0'
          ');',
        )
        .getSingle();
    expect(sumCheck.read<int>('bad'), 0);

    // Verify pre-import safety snapshot was created
    final List<File> backups = await backupEngine.listLocalBackupFiles();
    expect(backups, isNotEmpty);
  });
}
