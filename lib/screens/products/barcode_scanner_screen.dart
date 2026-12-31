// lib/screens/products/barcode_scanner_screen.dart
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'package:easy_localization/easy_localization.dart';

class BarcodeScannerScreen extends StatefulWidget {
  const BarcodeScannerScreen({super.key});

  @override
  State<BarcodeScannerScreen> createState() => _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends State<BarcodeScannerScreen> {
  late final MobileScannerController _controller;
  final TextEditingController _keyboardBarcodeController =
      TextEditingController();
  final FocusNode _keyboardBarcodeFocus = FocusNode();
  bool _hasScanned = false;
  bool _isRestarting = false;

  @override
  void initState() {
    super.initState();
    _controller = MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
      facing: CameraFacing.back,
    );
  }

  Future<void> _retryCamera() async {
    if (_isRestarting || !mounted) return;
    setState(() => _isRestarting = true);

    try {
      await _controller.stop();
      await _controller.start();
    } catch (error, stackTrace) {
      debugPrint('[BarcodeScanner] Camera retry failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    } finally {
      if (mounted) setState(() => _isRestarting = false);
    }
  }

  Future<void> _toggleTorch() async {
    try {
      await _controller.toggleTorch();
    } catch (error) {
      debugPrint('[BarcodeScanner] Torch unavailable: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    }
  }

  void _returnBarcode(String value) {
    if (_hasScanned || !mounted) return;
    final barcode = value.trim();
    if (barcode.isEmpty) return;

    _hasScanned = true;
    Navigator.pop(context, barcode);
  }

  void _onDetect(BarcodeCapture capture) {
    if (_hasScanned || !mounted) return;

    final barcode = capture.barcodes
        .map((item) => item.rawValue)
        .whereType<String>()
        .firstWhere((value) => value.trim().isNotEmpty, orElse: () => '');
    _returnBarcode(barcode);
  }

  @override
  void dispose() {
    _controller.dispose();
    _keyboardBarcodeController.dispose();
    _keyboardBarcodeFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text('scan_barcode'.tr()),
        backgroundColor: Colors.teal.shade700,
        foregroundColor: Colors.white,
        actions: [
          if (!kIsWeb)
            ValueListenableBuilder<MobileScannerState>(
              valueListenable: _controller,
              builder: (context, state, child) => IconButton(
                tooltip: 'torch'.tr(),
                icon: Icon(
                  state.torchState == TorchState.on ? Icons.flash_on : Icons.flash_off,
                  color: Colors.yellow,
                ),
                onPressed: _toggleTorch,
              ),
            ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              errorBuilder: (context, error) {
                debugPrint('[BarcodeScanner] Camera initialization error: $error');
                final details = error.errorDetails?.message;
                final diagnostic = details == null || details.trim().isEmpty
                    ? error.errorCode.name
                    : '${error.errorCode.name}: $details';

                return ColoredBox(
                  color: Colors.black,
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.camera_alt_outlined,
                            color: Colors.white,
                            size: 48,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'camera_start_failed'.tr(),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 10),
                          SelectableText(
                            diagnostic,
                            textAlign: TextAlign.center,
                                                        style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 18),
                          FilledButton.icon(
                            onPressed: _isRestarting ? null : _retryCamera,
                            icon: _isRestarting
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.refresh),
                            label: Text('retry'.tr()),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          IgnorePointer(
            child: Center(
              child: Container(
                width: 280,
                height: 180,
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.green, width: 3),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          if (kIsWeb)
            Positioned(
              top: 16,
              left: 16,
              right: 16,
              child: Material(
                color: Colors.white,
                elevation: 8,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: TextField(
                    controller: _keyboardBarcodeController,
                    focusNode: _keyboardBarcodeFocus,
                    autofocus: true,
                    textInputAction: TextInputAction.done,
                    keyboardType: TextInputType.text,
                    onSubmitted: (value) {
                      _returnBarcode(value);
                      _keyboardBarcodeController.clear();
                    },
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      prefixIcon: const Icon(Icons.keyboard),
                      hintText: 'barcode_scanner_computer_hint'.tr(),
                      suffixIcon: IconButton(
                        tooltip: 'retry'.tr(),
                        icon: const Icon(Icons.check_circle_outline),
                        onPressed: () {
                          _returnBarcode(_keyboardBarcodeController.text);
                          _keyboardBarcodeController.clear();
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
