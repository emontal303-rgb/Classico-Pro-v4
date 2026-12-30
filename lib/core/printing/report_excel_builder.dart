import 'dart:isolate';
import 'dart:typed_data';

import 'package:classico_pro/core/accounting/money.dart';
import 'package:excel/excel.dart';

/// Column/row payload transferable across `Isolate.run` for `.xlsx` export.
class ExcelTablePayload {
  const ExcelTablePayload({
    required this.sheetName,
    required this.title,
    required this.subtitle,
    required this.headers,
    required this.rows,
    this.summaryPairs = const <List<String>>[],
  });

  final String sheetName;
  final String title;
  final String subtitle;
  final List<String> headers;
  final List<List<Object?>> rows;
  final List<List<String>> summaryPairs;
}

/// Builds clean `.xlsx` bytes inside `Isolate.run` so exporting thousands of
/// report/archive rows never blocks the UI thread.
abstract final class ReportExcelBuilder {
  static Future<Uint8List> buildWorkbookBytes(ExcelTablePayload payload) {
    return Isolate.run<Uint8List>(() => _encodeSync(payload));
  }

  /// Helper formatting piasters to exact numeric EGP `double` strictly at the
  /// Excel cell boundary (internal math stays integer piasters).
  static double piastersToCellDouble(int piasters) => piasters / 100.0;

  static String formatPiastersText(int piasters) =>
      Money.fromPiasters(piasters).formatEgp();

  static Uint8List _encodeSync(ExcelTablePayload payload) {
    final Excel excel = Excel.createExcel();
    final String? defaultSheet = excel.getDefaultSheet();
    final String safeName = payload.sheetName
        .replaceAll(RegExp(r'[\\/*?:\[\]]'), '_')
        .trim();
    final String sheetName = safeName.isEmpty
        ? 'Report'
        : (safeName.length > 30 ? safeName.substring(0, 30) : safeName);

    if (defaultSheet != null && defaultSheet != sheetName) {
      excel.rename(defaultSheet, sheetName);
    }
    final Sheet sheet = excel[sheetName];

    sheet.appendRow(<CellValue?>[TextCellValue(payload.title)]);
    if (payload.subtitle.trim().isNotEmpty) {
      sheet.appendRow(<CellValue?>[TextCellValue(payload.subtitle)]);
    }
    sheet.appendRow(<CellValue?>[TextCellValue('')]);

    if (payload.summaryPairs.isNotEmpty) {
      for (final List<String> pair in payload.summaryPairs) {
        sheet.appendRow(
          pair.map((String s) => TextCellValue(s)).toList(growable: false),
        );
      }
      sheet.appendRow(<CellValue?>[TextCellValue('')]);
    }

    sheet.appendRow(
      payload.headers
          .map((String h) => TextCellValue(h))
          .toList(growable: false),
    );

    for (final List<Object?> row in payload.rows) {
      sheet.appendRow(row.map(_toCellValue).toList(growable: false));
    }

    final List<int>? bytes = excel.encode();
    if (bytes == null) {
      throw StateError('Failed to encode Excel workbook bytes.');
    }
    return Uint8List.fromList(bytes);
  }

  static CellValue? _toCellValue(Object? value) {
    if (value == null) return null;
    if (value is int) return IntCellValue(value);
    if (value is double) return DoubleCellValue(value);
    return TextCellValue(value.toString());
  }
}
