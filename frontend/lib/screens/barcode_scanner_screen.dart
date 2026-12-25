import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../services/keep_screen_on.dart';
import '../theme/app_colors.dart';
import '../utils/barcode_confirm.dart';

/// The box the barcode has to be in; only this part of the picture is read.
const _frameSize = Size(280, 170);

/// Full-screen barcode scanner — Section 4 of the "+" choice sheet's new
/// "Barcode Scan" option. Pops with the scanned barcode string on success;
/// pops with `null` if the user backs out without a successful scan.
class BarcodeScannerScreen extends StatefulWidget {
  const BarcodeScannerScreen({super.key});

  @override
  State<BarcodeScannerScreen> createState() => _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends State<BarcodeScannerScreen> {
  // Product barcodes only (packets), not QR codes or shipping labels.
  final MobileScannerController _controller = MobileScannerController(
    formats: const [BarcodeFormat.ean13, BarcodeFormat.ean8, BarcodeFormat.upcA, BarcodeFormat.upcE],
  );

  // The same number must be read 3 times in a row (about half a second of
  // holding steady), and pass the barcode check digit, before it counts.
  final BarcodeConfirmer _confirmer = BarcodeConfirmer();
  Timer? _staleTimer;

  @override
  void initState() {
    super.initState();
    keepScreenOn(true);
  }

  // Guards against onDetect firing again while the pop is in flight.
  bool _handled = false;

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    String? value;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw == null) continue;
      // UPC-E is a short form whose last digit isn't a plain check digit.
      final ok = barcode.format == BarcodeFormat.upcE ? RegExp(r'^\d{6,8}$').hasMatch(raw) : isValidProductBarcode(raw);
      if (ok) {
        value = raw;
        break;
      }
    }
    if (value == null) return;

    final confirmed = _confirmer.add(value, DateTime.now());
    _staleTimer?.cancel();
    if (confirmed == null) {
      setState(() {});
      // Barcode moved out of view: drop the half-done check.
      _staleTimer = Timer(_confirmer.maxGap, () {
        if (mounted) setState(_confirmer.reset);
      });
      return;
    }
    _handled = true;
    HapticFeedback.mediumImpact();
    setState(() {});
    Future<void>.delayed(const Duration(milliseconds: 350), () {
      if (mounted) Navigator.of(context).pop(confirmed);
    });
  }

  @override
  void dispose() {
    keepScreenOn(false);
    _staleTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  String get _hint {
    if (_handled) return 'Got it';
    if (_confirmer.candidate != null) return 'Hold steady...';
    return 'Place the barcode inside the frame';
  }

  Color get _frameColor {
    if (_handled) return const Color(0xFF34C685);
    if (_confirmer.candidate != null) return const Color(0xFFF7C873);
    return AppColors.primary;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Scan Barcode'),
        actions: [
          ValueListenableBuilder<MobileScannerState>(
            valueListenable: _controller,
            builder: (context, state, child) {
              final isOn = state.torchState == TorchState.on;
              return IconButton(
                tooltip: 'Toggle flash',
                icon: Icon(isOn ? Icons.flash_on_rounded : Icons.flash_off_rounded),
                onPressed: () => _controller.toggleTorch(),
              );
            },
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) => MobileScanner(
          controller: _controller,
          onDetect: _onDetect,
          scanWindow: Rect.fromCenter(
            center: constraints.biggest.center(Offset.zero),
            width: _frameSize.width,
            height: _frameSize.height,
          ),
          // Camera-permission-denied (or any other scanner failure) lands
          // here — a clear message instead of a crash, per the task's
          // explicit requirement.
          errorBuilder: (context, error, child) {
            final message = error.errorCode == MobileScannerErrorCode.permissionDenied
                ? 'Camera permission is needed to scan barcodes. Please allow '
                      'camera access in your device settings and try again.'
                : "Couldn't start the camera. Please try again.";
            return ColoredBox(
              color: Colors.black,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.no_photography_rounded, color: Colors.white70, size: 40),
                      const SizedBox(height: 16),
                      Text(
                        message,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.4),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
          overlayBuilder: (context, constraints) => Stack(
            children: [
              Center(
                child: AnimatedContainer(
                  key: const Key('barcode-frame'),
                  duration: const Duration(milliseconds: 200),
                  width: _frameSize.width,
                  height: _frameSize.height,
                  decoration: BoxDecoration(
                    border: Border.all(color: _frameColor, width: 3),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: _handled
                      ? const Center(child: Icon(Icons.check_circle_rounded, color: Color(0xFF34C685), size: 48))
                      : null,
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 48,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _hint,
                      key: const Key('barcode-hint'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: 160,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: _handled ? 1 : _confirmer.progress,
                          minHeight: 5,
                          backgroundColor: Colors.white24,
                          color: _frameColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
