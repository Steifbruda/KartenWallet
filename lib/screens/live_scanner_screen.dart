import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart' as ms;

class LiveScannerScreen extends StatefulWidget {
  const LiveScannerScreen({super.key});

  @override
  State<LiveScannerScreen> createState() => _LiveScannerScreenState();
}

class _LiveScannerScreenState extends State<LiveScannerScreen> {
  final ms.MobileScannerController _controller = ms.MobileScannerController();
  bool _handled = false;
  bool _torchOn = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _mapMobileScannerFormat(ms.BarcodeFormat format) {
    switch (format) {
      case ms.BarcodeFormat.qrCode:
        return 'QR';
      case ms.BarcodeFormat.ean13:
        return 'EAN13';
      case ms.BarcodeFormat.ean8:
        return 'EAN8';
      case ms.BarcodeFormat.upcA:
        return 'UPCA';
      case ms.BarcodeFormat.aztec:
        return 'AZTEC';
      case ms.BarcodeFormat.dataMatrix:
        return 'DATAMATRIX';
      case ms.BarcodeFormat.pdf417:
        return 'PDF417';
      default:
        return 'CODE128';
    }
  }

  Future<void> _toggleTorch() async {
    try {
      await _controller.toggleTorch();
      if (!mounted) return;
      setState(() => _torchOn = !_torchOn);
    } catch (_) {}
  }

  Future<void> _switchCamera() async {
    try {
      await _controller.switchCamera();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text('Karte live scannen'),
        actions: [
          IconButton(
            onPressed: _toggleTorch,
            tooltip: _torchOn ? 'Licht aus' : 'Licht an',
            icon: Icon(
              _torchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
            ),
          ),
          IconButton(
            onPressed: _switchCamera,
            tooltip: 'Kamera wechseln',
            icon: const Icon(Icons.cameraswitch_outlined),
          ),
        ],
      ),
      body: Stack(
        children: [
          ms.MobileScanner(
            controller: _controller,
            onDetect: (ms.BarcodeCapture capture) {
              if (_handled) return;
              for (final barcode in capture.barcodes) {
                final raw = barcode.rawValue?.trim();
                if (raw != null && raw.isNotEmpty) {
                  _handled = true;
                  HapticFeedback.mediumImpact();
                  Navigator.of(context)
                      .pop((raw, _mapMobileScannerFormat(barcode.format)));
                  return;
                }
              }
            },
            errorBuilder: (_, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Kamera konnte nicht gestartet werden:\n${error.errorCode.name}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14),
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              color: Colors.black.withValues(alpha: 0.65),
              child: const Text(
                'Strichcode oder QR-Code ruhig vor die Kamera halten',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
