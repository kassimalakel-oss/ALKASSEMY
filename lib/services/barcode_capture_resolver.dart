import 'package:mobile_scanner/mobile_scanner.dart';

/// Extracts the first usable value from a scanner event.
///
/// Kept independent from the camera widget so scanner events can be simulated
/// deterministically in unit tests without camera hardware or platform channels.
String? firstUsableBarcodeValue(BarcodeCapture capture) {
  for (final barcode in capture.barcodes) {
    final value = barcode.rawValue?.trim();
    if (value != null && value.isNotEmpty) {
      return value;
    }
  }
  return null;
}
