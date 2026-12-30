import 'dart:isolate';
import 'dart:typed_data';

import 'package:classico_pro/core/printing/print_models.dart';
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:image/image.dart' as img;
import 'package:printing/printing.dart';

/// Pure isolate-safe payload for converting RGBA pixels into crisp 1-bit B&W.
class _RasterThresholdJob {
  const _RasterThresholdJob({
    required this.rgbaBytes,
    required this.sourceWidth,
    required this.sourceHeight,
    required this.targetWidth,
    required this.threshold,
  });

  final Uint8List rgbaBytes;
  final int sourceWidth;
  final int sourceHeight;
  final int targetWidth;
  final int threshold;
}

/// Converts shaped Arabic PDF receipts into crisp monochrome 1-bit raster
/// ESC/POS byte streams (`GS v 0` / `GS ( L`) so thermal printers NEVER break
/// or reverse Arabic ligatures.
abstract final class ThermalRasterizer {
  /// Converts an RGBA buffer into a high-contrast black-and-white [img.Image]
  /// resized to [targetWidth] (padded to a multiple of 8 dots).
  static img.Image monochromeImageFromRgba({
    required Uint8List rgbaBytes,
    required int sourceWidth,
    required int sourceHeight,
    required int targetWidth,
    int threshold = 180,
  }) {
    final img.Image raw = img.Image.fromBytes(
      width: sourceWidth,
      height: sourceHeight,
      bytes: rgbaBytes.buffer,
      bytesOffset: rgbaBytes.offsetInBytes,
      numChannels: 4,
      order: img.ChannelOrder.rgba,
    );
    final int alignedWidth = ((targetWidth + 7) ~/ 8) * 8;
    final img.Image scaled = raw.width == alignedWidth
        ? raw
        : img.copyResize(raw, width: alignedWidth);

    final img.Image mono = img.Image(
      width: scaled.width,
      height: scaled.height,
      numChannels: 3,
    );
    for (int y = 0; y < scaled.height; y++) {
      for (int x = 0; x < scaled.width; x++) {
        final img.Pixel p = scaled.getPixel(x, y);
        // Treat transparent pixels as white paper background.
        final double alpha = p.a / 255.0;
        final double r = (p.r * alpha) + (255.0 * (1.0 - alpha));
        final double g = (p.g * alpha) + (255.0 * (1.0 - alpha));
        final double b = (p.b * alpha) + (255.0 * (1.0 - alpha));
        final int luma = (0.299 * r + 0.587 * g + 0.114 * b).round();
        final int bw = luma < threshold ? 0 : 255;
        mono.setPixelRgb(x, y, bw, bw, bw);
      }
    }
    return mono;
  }

  /// Renders a monochrome PDF document at `203 DPI` and emits ready-to-send
  /// ESC/POS bytes using `esc_pos_utils_plus`.
  static Future<Uint8List> pdfToEscPosBytes({
    required Uint8List pdfBytes,
    required ThermalPaperSize paperSize,
    bool cut = true,
  }) async {
    final PaperSize escPaper = paperSize == ThermalPaperSize.mm58
        ? PaperSize.mm58
        : PaperSize.mm80;
    final CapabilityProfile profile = await CapabilityProfile.load();
    final Generator generator = Generator(escPaper, profile);

    final List<int> out = <int>[];
    out.addAll(generator.reset());

    await for (final PdfRaster page in Printing.raster(pdfBytes, dpi: 203)) {
      final _RasterThresholdJob job = _RasterThresholdJob(
        rgbaBytes: Uint8List.fromList(page.pixels),
        sourceWidth: page.width,
        sourceHeight: page.height,
        targetWidth: paperSize.dotsWidth,
        threshold: 180,
      );
      final Uint8List pngBytes = await Isolate.run<Uint8List>(() {
        final img.Image mono = monochromeImageFromRgba(
          rgbaBytes: job.rgbaBytes,
          sourceWidth: job.sourceWidth,
          sourceHeight: job.sourceHeight,
          targetWidth: job.targetWidth,
          threshold: job.threshold,
        );
        return Uint8List.fromList(img.encodePng(mono));
      });
      final img.Image? decoded = img.decodePng(pngBytes);
      if (decoded != null) {
        out.addAll(
          generator.imageRaster(
            decoded,
            align: PosAlign.center,
            imageFn: PosImageFn.bitImageRaster,
          ),
        );
      }
    }

    out.addAll(generator.feed(2));
    if (cut) {
      out.addAll(generator.cut(mode: PosCutMode.partial));
    }
    return Uint8List.fromList(out);
  }
}
