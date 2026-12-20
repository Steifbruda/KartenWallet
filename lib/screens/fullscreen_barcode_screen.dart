import 'package:material_ui/material_ui.dart';
import 'package:barcode_widget/barcode_widget.dart';

import '../theme/app_colors.dart';

class FullscreenBarcodeScreen extends StatelessWidget {
  final String name;
  final String number;
  final Barcode barcode;
  final String data;
  final bool isQr;

  const FullscreenBarcodeScreen({
    super.key,
    required this.name,
    required this.number,
    required this.barcode,
    required this.data,
    required this.isQr,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF111827),
        elevation: 0,
        title: Text(
          name,
          style: const TextStyle(
            color: Color(0xFF111827),
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: RotatedBox(
            quarterTurns: isQr ? 0 : 1,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  BarcodeWidget(
                    barcode: barcode,
                    data: data,
                    width: isQr ? 290 : 420,
                    height: isQr ? 290 : 180,
                    drawText: false,
                    errorBuilder: (_, error) => Text(
                      'Code konnte nicht erzeugt werden:\n$error',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: dangerRed),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    number,
                    style: const TextStyle(
                      color: Color(0xFF111827),
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
