import 'dart:io';
import 'dart:typed_data';

import 'package:classico_pro/core/printing/document_print_service.dart';
import 'package:classico_pro/core/printing/print_models.dart';
import 'package:classico_pro/core/printing/thermal_rasterizer.dart';
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/widgets.dart' as pw;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late pw.Font regular;
  late pw.Font bold;
  late DocumentPrintService printer;

  setUpAll(() {
    final ByteData regData = ByteData.sublistView(
      File('assets/fonts/Cairo-Regular.ttf').readAsBytesSync(),
    );
    final ByteData boldData = ByteData.sublistView(
      File('assets/fonts/Cairo-Bold.ttf').readAsBytesSync(),
    );
    regular = pw.Font.ttf(regData);
    bold = pw.Font.ttf(boldData);
    printer = DocumentPrintService();
  });

  test('builds valid B&W Arabic thermal receipt PDFs for 58mm and 80mm', () async {
    final ReceiptDocument doc = ReceiptDocument(
      businessName: 'كلاسيكو برو',
      title: 'فاتورة جلسة — PlayStation 1',
      referenceCode: 'REF12345',
      issuedAtLocal: DateTime(2026, 12, 28, 14, 30),
      cashierName: 'أحمد الكاشير',
      timeDetailLabel: 'وقت اللعب (01:30:00)',
      timeCostPiasters: 9000,
      lines: const <ReceiptLineItem>[
        ReceiptLineItem(
          name: 'قهوة تركي محوج',
          qty: 2,
          unitPricePiasters: 2500,
          totalPiasters: 5000,
        ),
        ReceiptLineItem(
          name: 'بيبسي كانز',
          qty: 1,
          unitPricePiasters: 2000,
          totalPiasters: 2000,
        ),
      ],
      subtotalPiasters: 16000,
      totalPiasters: 16000,
      paymentMethodLabel: 'نقدي',
    );

    for (final ThermalPaperSize size in ThermalPaperSize.values) {
      final Uint8List pdf = await printer.buildReceiptPdf(
        doc,
        paperSize: size,
        regularFontOverride: regular,
        boldFontOverride: bold,
      );
      expect(pdf.length, greaterThan(2000));
      expect(String.fromCharCodes(pdf.sublist(0, 5)), '%PDF-');
    }
  });

  test('builds valid Arabic kitchen bon and multi-page A4 customer statement PDF', () async {
    final Uint8List bon = await printer.buildKitchenBonPdf(
      KitchenBonDocument(
        businessName: 'كلاسيكو برو',
        sourceLabel: 'طاولة #105',
        issuedAtLocal: DateTime(2026, 12, 28, 15, 0),
        cashierName: 'محمود',
        lines: const <ReceiptLineItem>[
          ReceiptLineItem(
            name: 'شاي بالنعناع',
            qty: 3,
            unitPricePiasters: 1500,
            totalPiasters: 4500,
          ),
        ],
        notes: 'سكر خفيف',
      ),
      regularFontOverride: regular,
      boldFontOverride: bold,
    );
    expect(String.fromCharCodes(bon.sublist(0, 5)), '%PDF-');

    final List<CustomerStatementLine> manyLines = List<CustomerStatementLine>.generate(
      45,
      (int i) => CustomerStatementLine(
        dateLabel: '2026-12-28 12:${(i % 60).toString().padLeft(2, '0')}',
        description: 'طلب رقم $i',
        entryTypeLabel: i.isEven ? 'طلب آجل' : 'سداد',
        amountPiasters: i.isEven ? 2500 : -1000,
        runningBalancePiasters: (i + 1) * 500,
        processedByName: 'كاشير 1',
      ),
    );
    final Uint8List statement = await printer.buildCustomerStatementPdf(
      CustomerStatementDocument(
        businessName: 'كلاسيكو برو',
        customerName: 'محمد علي',
        customerPhone: '01012345678',
        generatedAtLocal: DateTime(2026, 12, 28, 18, 0),
        currentBalancePiasters: 170500,
        creditLimitPiasters: 300000,
        lines: manyLines,
      ),
      regularFontOverride: regular,
      boldFontOverride: bold,
    );
    expect(statement.length, greaterThan(4000));
    expect(String.fromCharCodes(statement.sublist(0, 5)), '%PDF-');
  });

  test('ThermalRasterizer thresholds RGBA strictly to black/white aligned to 8px and emits ESC/POS raster', () async {
    final img.Image sample = img.Image(width: 12, height: 8, numChannels: 4);
    for (int y = 0; y < 8; y++) {
      for (int x = 0; x < 12; x++) {
        if (x < 6) {
          sample.setPixelRgba(x, y, 10, 10, 10, 255); // Dark ink -> 0
        } else {
          sample.setPixelRgba(x, y, 250, 250, 250, 255); // Paper -> 255
        }
      }
    }
    final Uint8List rgba = sample.getBytes(order: img.ChannelOrder.rgba);
    final img.Image mono = ThermalRasterizer.monochromeImageFromRgba(
      rgbaBytes: rgba,
      sourceWidth: 12,
      sourceHeight: 8,
      targetWidth: 16,
      threshold: 180,
    );
    expect(mono.width % 8, 0);
    expect(mono.getPixel(0, 0).r, 0);
    expect(mono.getPixel(15, 0).r, 255);

    final CapabilityProfile profile = await CapabilityProfile.load();
    final Generator gen = Generator(PaperSize.mm58, profile);
    final List<int> escBytes = <int>[
      ...gen.reset(),
      ...gen.imageRaster(mono, imageFn: PosImageFn.bitImageRaster),
      ...gen.feed(1),
      ...gen.cut(mode: PosCutMode.partial),
    ];
    expect(escBytes, isNotEmpty);
    // GS v 0 header bytes (0x1D, 0x76, 0x30) must exist in the ESC/POS stream.
    bool foundGsV0 = false;
    for (int i = 0; i < escBytes.length - 2; i++) {
      if (escBytes[i] == 0x1D && escBytes[i + 1] == 0x76 && escBytes[i + 2] == 0x30) {
        foundGsV0 = true;
        break;
      }
    }
    expect(foundGsV0, isTrue);
  });
}
