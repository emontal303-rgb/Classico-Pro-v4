import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/updates/update_models.dart';
import 'package:flutter/material.dart';

String formatDesktopUpdateMb(int bytes) =>
    (bytes / (1024.0 * 1024.0)).toStringAsFixed(1);

class DesktopUpdateDialogHeader extends StatelessWidget {
  const DesktopUpdateDialogHeader({super.key, required this.isForced});
  final bool isForced;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    final Color accent = isForced
        ? t.danger
        : (t.isDark ? t.accent : t.accentStrong);
    final Color softBg = isForced ? t.dangerSoft : t.accentSoft;
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: 16,
        vertical: 14,
      ),
      decoration: BoxDecoration(
        color: t.surfaceHeader,
        border: Border(bottom: BorderSide(color: t.borderSubtle)),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: softBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: accent.withValues(alpha: 0.45)),
            ),
            child: Center(
              child: AppIcons.build(
                isForced ? AppIcons.shieldWarning : AppIcons.download,
                size: 20,
                color: accent,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  isForced
                      ? 'تحديث أمني إلزامي للبرنامج'
                      : 'يتوفر تحديث جديد للبرنامج',
                  style: TextStyle(
                    color: t.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isForced
                      ? 'يلزم التحديث للاستمرار بأمان واستقرار'
                      : 'يُنصح بالتحديث للحصول على أحدث المزايا والتحسينات',
                  style: TextStyle(color: t.textSecondary, fontSize: 11.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class DesktopUpdateVersionCompareRow extends StatelessWidget {
  const DesktopUpdateVersionCompareRow({
    super.key,
    required this.currentVersion,
    required this.newVersion,
  });

  final String currentVersion;
  final String newVersion;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    return Row(
      children: <Widget>[
        Expanded(
          child: Container(
            padding: const EdgeInsetsDirectional.symmetric(
              vertical: 10,
              horizontal: 12,
            ),
            decoration: BoxDecoration(
              color: t.surfaceElevated,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: t.borderSubtle),
            ),
            child: Column(
              children: <Widget>[
                Text(
                  'الإصدار الحالي',
                  style: TextStyle(
                    fontSize: 11,
                    color: t.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    'v$currentVersion',
                    style: AppTypography.tabular(
                      TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: t.textPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 10),
          child: AppIcons.build(
            AppIcons.caretEnd,
            size: 18,
            color: t.isDark ? t.accent : t.accentStrong,
          ),
        ),
        Expanded(
          child: Container(
            padding: const EdgeInsetsDirectional.symmetric(
              vertical: 10,
              horizontal: 12,
            ),
            decoration: BoxDecoration(
              color: t.successSoft,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: t.success.withValues(alpha: 0.45)),
            ),
            child: Column(
              children: <Widget>[
                Text(
                  'الإصدار الجديد',
                  style: TextStyle(
                    fontSize: 11,
                    color: t.success,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    'v$newVersion',
                    style: AppTypography.tabular(
                      TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: t.success,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class DesktopUpdateProgressPanel extends StatelessWidget {
  const DesktopUpdateProgressPanel({super.key, required this.update});
  final UpdateState update;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    final int percent = ((update.progress ?? 0) * 100).round().clamp(0, 100);
    return Container(
      padding: const EdgeInsetsDirectional.all(12),
      decoration: BoxDecoration(
        color: t.infoSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: t.info.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Expanded(
                child: Text(
                  update.totalBytes > 0
                      ? 'جارٍ تحميل التحديث (${formatDesktopUpdateMb(update.downloadedBytes)} / ${formatDesktopUpdateMb(update.totalBytes)} MB)...'
                      : 'جارٍ تحميل التحديث (${formatDesktopUpdateMb(update.downloadedBytes)} MB)...',
                  style: AppTypography.tabular(
                    TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: t.textPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 8,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: t.info,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  update.totalBytes > 0
                      ? '$percent%'
                      : '${formatDesktopUpdateMb(update.downloadedBytes)} MB',
                  style: AppTypography.tabular(
                    TextStyle(
                      color: t.onAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: update.progress,
              minHeight: 6,
              color: t.info,
            ),
          ),
        ],
      ),
    );
  }
}
