import 'package:flutter/services.dart';
import 'package:pdf/widgets.dart' as pw;

/// Loads and caches bundled offline `Cairo` TTF fonts for crisp Arabic PDF
/// shaping with zero internet or CDN dependency.
class PdfFontLoader {
  PdfFontLoader({
    this.regularAssetPath = 'assets/fonts/Cairo-Regular.ttf',
    this.boldAssetPath = 'assets/fonts/Cairo-Bold.ttf',
  });

  final String regularAssetPath;
  final String boldAssetPath;

  pw.Font? _regular;
  pw.Font? _bold;

  Future<({pw.Font regular, pw.Font bold})> load() async {
    final pw.Font? cachedReg = _regular;
    final pw.Font? cachedBold = _bold;
    if (cachedReg != null && cachedBold != null) {
      return (regular: cachedReg, bold: cachedBold);
    }
    final ByteData regBytes = await rootBundle.load(regularAssetPath);
    final ByteData boldBytes = await rootBundle.load(boldAssetPath);
    final pw.Font reg = pw.Font.ttf(regBytes);
    final pw.Font bold = pw.Font.ttf(boldBytes);
    _regular = reg;
    _bold = bold;
    return (regular: reg, bold: bold);
  }
}
