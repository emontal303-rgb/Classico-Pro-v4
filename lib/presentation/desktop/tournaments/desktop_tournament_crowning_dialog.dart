import 'dart:async';
import 'dart:ui' as ui;

import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/icons/brand_assets.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/sync/sync_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/tournaments/tournament_models.dart';
import 'package:classico_pro/core/tournaments/tournament_pdf_builder.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Offline QR Code modal displaying the safe `public_slug` URL (`tenant_id` hidden!).
class DesktopTournamentQrDialog extends ConsumerStatefulWidget {
  const DesktopTournamentQrDialog({
    super.key,
    required this.title,
    required this.url,
  });

  final String title;
  final String url;

  @override
  ConsumerState<DesktopTournamentQrDialog> createState() =>
      _DesktopTournamentQrDialogState();
}

class _DesktopTournamentQrDialogState
    extends ConsumerState<DesktopTournamentQrDialog> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() {
      if (mounted) unawaited(ref.read(syncProvider.notifier).syncNow());
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    final String title = widget.title;
    final String url = widget.url;
    return AlertDialog(
      title: Text('رابط التسجيل العام — $title'),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Semantics(
              label: 'رمز QR للتسجيل العام في بطولة $title',
              image: true,
              child: Container(
                padding: const EdgeInsetsDirectional.all(14),
                decoration: BoxDecoration(
                  // Optical scanner contrast requires crisp white/black QR regardless of theme.
                  color: const Color(0xFFFFFFFF),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: t.borderStrong),
                ),
                child: QrImageView(
                  data: url,
                  size: 200,
                  backgroundColor: const Color(0xFFFFFFFF),
                  eyeStyle: const QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: Color(0xFF000000),
                  ),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: Color(0xFF000000),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SelectableText(
              url,
              textDirection: TextDirection.ltr,
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              'آمن 100%: يستخدم public_slug فقط ولا يكشف معرّف الصالة.',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(color: t.success),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إغلاق'),
        ),
        FilledButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: url));
            if (context.mounted) {
              ref.read(toastProvider.notifier).success('تم نسخ رابط البطولة.');
            }
          },
          icon: AppIcons.build(AppIcons.copy, size: 16, color: t.onAccent),
          label: const Text('نسخ الرابط'),
        ),
      ],
    );
  }
}

/// Crowning dialog supporting B&W A4 PDF print + Dark-Gold shareable PNG card.
class DesktopTournamentCrowningDialog extends ConsumerStatefulWidget {
  const DesktopTournamentCrowningDialog({
    super.key,
    required this.detail,
  });

  final TournamentDetailVm detail;

  @override
  ConsumerState<DesktopTournamentCrowningDialog> createState() =>
      _DesktopTournamentCrowningDialogState();
}

class _DesktopTournamentCrowningDialogState
    extends ConsumerState<DesktopTournamentCrowningDialog> {
  final GlobalKey _cardKey = GlobalKey();
  bool _exporting = false;

  Future<void> _exportPng() async {
    setState(() => _exporting = true);
    try {
      final RenderRepaintBoundary? boundary =
          _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final ui.Image image = await boundary.toImage(pixelRatio: 2.5);
      final ByteData? data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) return;
      await Printing.sharePdf(
        bytes: data.buffer.asUint8List(),
        filename: 'crowning_${widget.detail.tournament.publicSlug}.png',
      );
    } on Exception catch (e) {
      if (mounted) ref.read(toastProvider.notifier).error('$e');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    final TournamentDetailVm d = widget.detail;
    final String businessName =
        ref.watch(activeStaffSessionProvider)?.businessName ?? 'Classico Pro';

    return AlertDialog(
      title: Text('حفل تتويج ${d.tournament.title}'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: RepaintBoundary(
            key: _cardKey,
            child: Container(
              padding: const EdgeInsetsDirectional.all(24),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[Color(0xFF0B1120), Color(0xFF1A2332)],
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFF59E0B), width: 2),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  AppIcons.build(
                    AppIcons.trophy,
                    size: 46,
                    color: const Color(0xFFFBBF24),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    businessName,
                    style: const TextStyle(
                      color: Color(0xFFFBBF24),
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    d.tournament.title,
                    style: const TextStyle(
                      color: Color(0xFFF8FAFC),
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: <Widget>[
                      _goldSlot('الوصيف', d.runnerUp, const Color(0xFFCBD5E1)),
                      const SizedBox(width: 10),
                      _goldSlot('البطل', d.champion, const Color(0xFFFBBF24), big: true),
                      const SizedBox(width: 10),
                      _goldSlot('الثالث', d.thirdPlace, const Color(0xFFD97706)),
                    ],
                  ),
                  if (d.prizes.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      children: d.prizes
                          .map(
                            (TournamentPrize p) => Container(
                              padding: const EdgeInsetsDirectional.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0x26F59E0B),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: const Color(0x66F59E0B)),
                              ),
                              child: Text(
                                '${p.rankLabel}: ${Money.fromPiasters(p.amountPiasters).formatEgp()}',
                                style: const TextStyle(
                                  color: Color(0xFFFDE68A),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          )
                          .toList(growable: false),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إغلاق'),
        ),
        OutlinedButton.icon(
          onPressed: _exporting ? null : _exportPng,
          icon: AppIcons.build(AppIcons.imageIcon, size: 16),
          label: const Text('مشاركة PNG ذهبي'),
        ),
        FilledButton.icon(
          onPressed: () async {
            await TournamentPdfBuilder.printCrowning(
              businessName: businessName,
              detail: d,
            );
          },
          icon: AppIcons.build(AppIcons.print, size: 16, color: t.onAccent),
          label: const Text('طباعة تقرير PDF (B&W)'),
        ),
      ],
    );
  }

  Widget _goldSlot(
    String rank,
    TournamentPlayerRow? p,
    Color ringColor, {
    bool big = false,
  }) {
    return Expanded(
      child: Container(
        padding: EdgeInsetsDirectional.symmetric(
          vertical: big ? 16 : 10,
          horizontal: 6,
        ),
        decoration: BoxDecoration(
          color: const Color(0xFF111827),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: ringColor, width: big ? 2 : 1),
        ),
        child: Column(
          children: <Widget>[
            if (p != null)
              BrandAssets.svgAsset(
                BrandAssets.curatedLogoPath(p.logoId),
                size: big ? 42 : 30,
              )
            else
              AppIcons.build(AppIcons.user, size: big ? 36 : 26, color: ringColor),
            const SizedBox(height: 6),
            Text(
              rank,
              style: TextStyle(
                color: ringColor,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              p?.nickname ?? '—',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: const Color(0xFFF8FAFC),
                fontSize: big ? 15 : 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
