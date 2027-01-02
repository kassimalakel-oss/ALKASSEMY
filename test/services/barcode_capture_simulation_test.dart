import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:alqasemysoft/services/barcode_capture_resolver.dart';

void main() {
  group('barcode capture simulation', () {
    test('resolves EAN-13 payload from a simulated scanner event', () {
      const capture = BarcodeCapture(
        barcodes: [
          Barcode(format: BarcodeFormat.ean13, rawValue: '5901234123457'),
        ],
      );

      expect(firstUsableBarcodeValue(capture), '5901234123457');
    });

    test('resolves EAN-8 payload from a simulated scanner event', () {
      const capture = BarcodeCapture(
        barcodes: [
          Barcode(format: BarcodeFormat.ean8, rawValue: '96385074'),
        ],
      );

      expect(firstUsableBarcodeValue(capture), '96385074');
    });

    test('resolves Code 128 payload without changing letters or separators', () {
      const capture = BarcodeCapture(
        barcodes: [
          Barcode(format: BarcodeFormat.code128, rawValue: 'ALQ-ITEM-0001'),
        ],
      );

      expect(firstUsableBarcodeValue(capture), 'ALQ-ITEM-0001');
    });

    test('resolves QR payload including a URL', () {
      const capture = BarcodeCapture(
        barcodes: [
          Barcode(
            format: BarcodeFormat.qrCode,
            rawValue: 'https://alqasemysoft.example/item/1001',
          ),
        ],
      );

      expect(
        firstUsableBarcodeValue(capture),
        'https://alqasemysoft.example/item/1001',
      );
    });

    test('skips null and whitespace-only values and chooses first valid code', () {
      const capture = BarcodeCapture(
        barcodes: [
          Barcode(format: BarcodeFormat.ean13, rawValue: null),
          Barcode(format: BarcodeFormat.ean8, rawValue: '   '),
          Barcode(format: BarcodeFormat.code128, rawValue: '  ITEM-002  '),
          Barcode(format: BarcodeFormat.qrCode, rawValue: 'SECOND-CODE'),
        ],
      );

      expect(firstUsableBarcodeValue(capture), 'ITEM-002');
    });

    test('returns null when the frame contains no usable barcode', () {
      const capture = BarcodeCapture(
        barcodes: [
          Barcode(format: BarcodeFormat.ean13, rawValue: null),
          Barcode(format: BarcodeFormat.qrCode, rawValue: '  '),
        ],
      );

      expect(firstUsableBarcodeValue(capture), isNull);
    });

    test('returns null for an empty scanner frame', () {
      const capture = BarcodeCapture();

      expect(firstUsableBarcodeValue(capture), isNull);
    });
  });
}
