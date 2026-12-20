import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart' as ms;

class LiveScannerScreen extends StatefulWidget {
  const LiveScannerScreen({super.key});

  @override
  State<LiveScannerScreen> createState() => _LiveScannerScreenState();
}

class _LiveScannerScreenState extends State<LiveScannerScreen> {
  bool _handled = false;

  String _mapMobileScannerFormat(ms.BarcodeFormat format) {
    switch (format) {
      case ms.BarcodeFormat.qrCode:
        return 'QR';
      case ms.BarcodeFormat.ean13:
        return 'EAN13';
      default:
        return 'CODE128';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text('Karte live scannen'),
      ),
      body: Stack(
        children: [
          ms.MobileScanner(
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
