import 'dart:math' as math;

import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../theme/app_colors.dart';
import '../widgets/barcode_utils.dart';

class FullscreenBarcodeScreen extends StatefulWidget {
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
  State<FullscreenBarcodeScreen> createState() =>
      _FullscreenBarcodeScreenState();
}

class _FullscreenBarcodeScreenState extends State<FullscreenBarcodeScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _enableKeepAwakeAndBrightness();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _disableKeepAwakeAndBrightness();
    } else if (state == AppLifecycleState.resumed && mounted) {
      _enableKeepAwakeAndBrightness();
    }
  }

  Future<void> _enableKeepAwakeAndBrightness() async {
    try {
      await WakelockPlus.enable();
    } catch (_) {}
    if (kIsWeb) return;
    try {
      await ScreenBrightness.instance.setApplicationScreenBrightness(1.0);
    } catch (_) {}
  }

  Future<void> _disableKeepAwakeAndBrightness() async {
    try {
      await WakelockPlus.disable();
    } catch (_) {}
    if (kIsWeb) return;
    try {
      await ScreenBrightness.instance.resetApplicationScreenBrightness();
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _disableKeepAwakeAndBrightness();
    super.dispose();
  }

  Future<void> _copyNumber() async {
    if (widget.number.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: widget.number));
    HapticFeedback.lightImpact();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Kartennummer kopiert')));
  }

  @override
  Widget build(BuildContext context) {
    final displayNumber = formatCardNumberForDisplay(widget.number);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF111827),
        elevation: 0,
        title: Text(
          widget.name,
          style: const TextStyle(
            color: Color(0xFF111827),
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          if (widget.number.trim().isNotEmpty)
            IconButton(
              onPressed: _copyNumber,
              tooltip: 'Nummer kopieren',
              icon: const Icon(Icons.copy_rounded),
            ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isLandscape = constraints.maxWidth > constraints.maxHeight;
            final rotate1d = !widget.isQr && !isLandscape;
            final availWidth = rotate1d
                ? constraints.maxHeight
                : constraints.maxWidth;
            final availHeight = rotate1d
                ? constraints.maxWidth
                : constraints.maxHeight;

            final double barcodeWidth;
            final double barcodeHeight;
            if (widget.isQr) {
              final side = math
                  .min(availWidth - 48, availHeight - 108)
                  .clamp(120.0, 300.0);
              barcodeWidth = side;
              barcodeHeight = side;
            } else {
              barcodeWidth = (availWidth - 48).clamp(180.0, 460.0);
              barcodeHeight = (availHeight - 116).clamp(90.0, 190.0);
            }

            return Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: RotatedBox(
                    quarterTurns: rotate1d ? 1 : 0,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        BarcodeWidget(
                          barcode: widget.barcode,
                          data: widget.data,
                          width: barcodeWidth,
                          height: barcodeHeight,
                          drawText: false,
                          errorBuilder: (_, error) => Text(
                            'Code konnte nicht erzeugt werden:\n$error',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: dangerRed),
                          ),
                        ),
                        const SizedBox(height: 16),
                        InkWell(
                          onTap: _copyNumber,
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            child: Text(
                              displayNumber,
                              style: const TextStyle(
                                color: Color(0xFF111827),
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
