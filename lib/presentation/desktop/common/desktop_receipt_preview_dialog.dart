import 'dart:typed_data';

import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/printing/document_print_service.dart';
import 'package:classico_pro/core/printing/print_models.dart';
import 'package:classico_pro/core/settings/identity_pricing_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

/// Remembers the operator's last chosen thermal roll width during the session.
ThermalPaperSize _lastThermalPaperSize = ThermalPaperSize.mm80;

/// Opens a modern Thermal Receipt Print Preview modal with live `58mm`/`80mm`
/// selector, company logo, zoomable B&W PDF preview, and direct print/share.
Future<void> showDesktopReceiptPreviewDialog({
  required BuildContext context,
  required WidgetRef ref,
  required ReceiptDocument doc,
}) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => _DesktopReceiptPreviewDialog(doc: doc),
  );
}

/// Opens a modern Kitchen Bon Print Preview modal with live `58mm`/`80mm`
/// selector and direct print/share.
Future<void> showDesktopKitchenBonPreviewDialog({
  required BuildContext context,
  required WidgetRef ref,
  required KitchenBonDocument bon,
}) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => _DesktopKitchenBonPreviewDialog(bon: bon),
  );
}

class _DesktopReceiptPreviewDialog extends ConsumerStatefulWidget {
  const _DesktopReceiptPreviewDialog({required this.doc});
  final ReceiptDocument doc;

  @override
  ConsumerState<_DesktopReceiptPreviewDialog> createState() =>
      _DesktopReceiptPreviewDialogState();
}

class _DesktopReceiptPreviewDialogState
    extends ConsumerState<_DesktopReceiptPreviewDialog> {
  ThermalPaperSize _paperSize = _lastThermalPaperSize;
  Uint8List? _lastPdfBytes;

  Future<Uint8List> _buildPdf(PdfPageFormat _) async {
    final identity = ref.read(identityPricingProvider);
    final Uint8List? logoBytes =
        widget.doc.logoBytes ??
        await DocumentPrintService.resolveLogoBytes(
          customLogoPath: identity.logoPath,
        );
    final String effectiveName = identity.businessName.trim().isNotEmpty
        ? identity.businessName.trim()
        : widget.doc.businessName;
    final ReceiptDocument hydrated = ReceiptDocument(
      businessName: effectiveName,
      title: widget.doc.title,
      referenceCode: widget.doc.referenceCode,
      issuedAtLocal: widget.doc.issuedAtLocal,
      cashierName: widget.doc.cashierName,
      timeDetailLabel: widget.doc.timeDetailLabel,
      timeCostPiasters: widget.doc.timeCostPiasters,
      lines: widget.doc.lines,
      subtotalPiasters: widget.doc.subtotalPiasters,
      totalPiasters: widget.doc.totalPiasters,
      paymentMethodLabel: widget.doc.paymentMethodLabel,
      customerName: widget.doc.customerName,
      footerNote: widget.doc.footerNote,
      logoBytes: logoBytes,
    );
    final Uint8List bytes = await ref
        .read(documentPrintServiceProvider)
        .buildReceiptPdf(hydrated, paperSize: _paperSize);
    _lastPdfBytes = bytes;
    return bytes;
  }

  @override
  Widget build(BuildContext context) {
    return _PrintPreviewShell(
      title: 'معاينة الفاتورة الحرارية',
      subtitle: widget.doc.title,
      paperSize: _paperSize,
      onPaperSizeChanged: (ThermalPaperSize next) {
        _lastThermalPaperSize = next;
        setState(() => _paperSize = next);
      },
      pdfName: 'receipt_${widget.doc.referenceCode}.pdf',
      buildPdf: _buildPdf,
      onShare: () async {
        final Uint8List bytes =
            _lastPdfBytes ?? await _buildPdf(PdfPageFormat.roll80);
        await Printing.sharePdf(
          bytes: bytes,
          filename: 'receipt_${widget.doc.referenceCode}.pdf',
        );
      },
    );
  }
}

class _DesktopKitchenBonPreviewDialog extends ConsumerStatefulWidget {
  const _DesktopKitchenBonPreviewDialog({required this.bon});
  final KitchenBonDocument bon;

  @override
  ConsumerState<_DesktopKitchenBonPreviewDialog> createState() =>
      _DesktopKitchenBonPreviewDialogState();
}

class _DesktopKitchenBonPreviewDialogState
    extends ConsumerState<_DesktopKitchenBonPreviewDialog> {
  ThermalPaperSize _paperSize = _lastThermalPaperSize;
  Uint8List? _lastPdfBytes;

  Future<Uint8List> _buildPdf(PdfPageFormat _) async {
    final Uint8List bytes = await ref
        .read(documentPrintServiceProvider)
        .buildKitchenBonPdf(widget.bon, paperSize: _paperSize);
    _lastPdfBytes = bytes;
    return bytes;
  }

  @override
  Widget build(BuildContext context) {
    return _PrintPreviewShell(
      title: 'معاينة بون المطبخ',
      subtitle: widget.bon.sourceLabel,
      paperSize: _paperSize,
      onPaperSizeChanged: (ThermalPaperSize next) {
        _lastThermalPaperSize = next;
        setState(() => _paperSize = next);
      },
      pdfName: 'kitchen_bon.pdf',
      buildPdf: _buildPdf,
      onShare: () async {
        final Uint8List bytes =
            _lastPdfBytes ?? await _buildPdf(PdfPageFormat.roll80);
        await Printing.sharePdf(bytes: bytes, filename: 'kitchen_bon.pdf');
      },
    );
  }
}

class _PrintPreviewShell extends StatelessWidget {
  const _PrintPreviewShell({
    required this.title,
    required this.subtitle,
    required this.paperSize,
    required this.onPaperSizeChanged,
    required this.pdfName,
    required this.buildPdf,
    required this.onShare,
  });

  final String title;
  final String subtitle;
  final ThermalPaperSize paperSize;
  final ValueChanged<ThermalPaperSize> onPaperSizeChanged;
  final String pdfName;
  final Future<Uint8List> Function(PdfPageFormat) buildPdf;
  final Future<void> Function() onShare;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final Color accentFg = tokens.isDark ? tokens.accent : tokens.accentStrong;
    final PdfPageFormat rollFormat = PdfPageFormat(
      paperSize.widthMm * PdfPageFormat.mm,
      210 * PdfPageFormat.mm,
    );

    return AlertDialog(
      backgroundColor: tokens.surfaceElevated,
      insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      titlePadding: const EdgeInsetsDirectional.fromSTEB(24, 18, 24, 10),
      contentPadding: const EdgeInsetsDirectional.fromSTEB(24, 0, 24, 12),
      title: Row(
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: tokens.accentSoft,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Center(
              child: AppIcons.build(AppIcons.print, size: 20, color: accentFg),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 12, color: tokens.textSecondary),
                ),
              ],
            ),
          ),
          SegmentedButton<ThermalPaperSize>(
            segments: const <ButtonSegment<ThermalPaperSize>>[
              ButtonSegment<ThermalPaperSize>(
                value: ThermalPaperSize.mm58,
                label: Text('58mm'),
              ),
              ButtonSegment<ThermalPaperSize>(
                value: ThermalPaperSize.mm80,
                label: Text('80mm'),
              ),
            ],
            selected: <ThermalPaperSize>{paperSize},
            onSelectionChanged: (Set<ThermalPaperSize> s) =>
                onPaperSizeChanged(s.first),
          ),
        ],
      ),
      content: SizedBox(
        width: 520,
        height: 480,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Container(
            decoration: BoxDecoration(
              color: tokens.surface,
              border: Border.all(color: tokens.borderSubtle),
              borderRadius: BorderRadius.circular(12),
            ),
            child: PdfPreview(
              key: ValueKey<ThermalPaperSize>(paperSize),
              build: buildPdf,
              pdfFileName: pdfName,
              initialPageFormat: rollFormat,
              canChangePageFormat: false,
              canChangeOrientation: false,
              canDebug: false,
              allowPrinting: true,
              allowSharing: true,
              scrollViewDecoration: BoxDecoration(color: tokens.surface),
              loadingWidget: const Center(child: CircularProgressIndicator()),
            ),
          ),
        ),
      ),
      actions: <Widget>[
        OutlinedButton.icon(
          onPressed: onShare,
          icon: AppIcons.build(AppIcons.share, size: 16),
          label: const Text('حفظ / مشاركة PDF'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إغلاق'),
        ),
      ],
    );
  }
}
