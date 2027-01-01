import 'package:classico_pro/core/backup/backup_engine.dart';
import 'package:classico_pro/core/backup/backup_scheduler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('retention caps keep strictly 6 local and 6 cloud auto-backups', () {
    expect(BackupEngine.localHourlyKeep, 6);
    expect(BackupEngine.cloudHourlyKeep, 6);
  });

  test('staggered 6h schedule never runs local and cloud simultaneously', () {
    final DateTime t0 = DateTime.utc(2027, 1, 1, 0, 0);

    // First boot: local runs first, cloud waits >= 3h.
    expect(
      evaluateStaggeredBackupDue(
        nowUtc: t0,
        lastLocalUtc: null,
        lastCloudUtc: null,
        canUploadCloud: true,
      ),
      (runLocal: true, runCloud: false),
    );

    // 1h later: neither is due.
    expect(
      evaluateStaggeredBackupDue(
        nowUtc: t0.add(const Duration(hours: 1)),
        lastLocalUtc: t0,
        lastCloudUtc: null,
        canUploadCloud: true,
      ),
      (runLocal: false, runCloud: false),
    );

    // 3h later: cloud runs (offset by +3h from local!).
    final DateTime t3 = t0.add(const Duration(hours: 3));
    expect(
      evaluateStaggeredBackupDue(
        nowUtc: t3,
        lastLocalUtc: t0,
        lastCloudUtc: null,
        canUploadCloud: true,
      ),
      (runLocal: false, runCloud: true),
    );

    // 4h later: neither is due.
    expect(
      evaluateStaggeredBackupDue(
        nowUtc: t0.add(const Duration(hours: 4)),
        lastLocalUtc: t0,
        lastCloudUtc: t3,
        canUploadCloud: true,
      ),
      (runLocal: false, runCloud: false),
    );

    // 6h later: local runs again (cloud stays off this tick).
    final DateTime t6 = t0.add(const Duration(hours: 6));
    expect(
      evaluateStaggeredBackupDue(
        nowUtc: t6,
        lastLocalUtc: t0,
        lastCloudUtc: t3,
        canUploadCloud: true,
      ),
      (runLocal: true, runCloud: false),
    );

    // 9h later: cloud runs again (strictly 3h after t6 and 6h after t3).
    final DateTime t9 = t0.add(const Duration(hours: 9));
    expect(
      evaluateStaggeredBackupDue(
        nowUtc: t9,
        lastLocalUtc: t6,
        lastCloudUtc: t3,
        canUploadCloud: true,
      ),
      (runLocal: false, runCloud: true),
    );

    // Subordinate/offline device never triggers cloud upload.
    expect(
      evaluateStaggeredBackupDue(
        nowUtc: t9,
        lastLocalUtc: t6,
        lastCloudUtc: t3,
        canUploadCloud: false,
      ),
      (runLocal: false, runCloud: false),
    );
  });
}
