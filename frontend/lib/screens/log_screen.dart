import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../utils/camera_errors.dart';
import '../theme/app_colors.dart';
import 'analyzing_screen.dart';

/// Capture screen — design/Live AI Camera Viewfinder.png. Keeps the
/// scan-frame visual style but deliberately drops the "live AI detection"
/// overlay (real-time dish-label + kcal) shown in the Figma mock — per
/// CLAUDE.md's rejected-approaches note, our pipeline is a single photo
/// capture -> backend analyze (2-3s), not live-frame detection. Just a
/// capture button here; Capture -> Analyzing -> Result is the real flow.
class LogScreen extends StatefulWidget {
  const LogScreen({super.key, this.mealType});

  /// Lowercase meal-type key ('breakfast' | 'lunch' | 'dinner' | 'snack')
  /// when this flow was started from a specific Home "Today's Meals" card.
  /// Null for the generic bottom-nav camera FAB. Threaded through to
  /// Confirm & Log so its "Meal Type" selector lands pre-set.
  final String? mealType;

  @override
  State<LogScreen> createState() => _LogScreenState();
}

class _LogScreenState extends State<LogScreen> {
  final _picker = ImagePicker();
  bool _isPicking = false;
  bool _flashOn = false;

  Future<void> _capture() async {
    if (_isPicking) return;
    setState(() => _isPicking = true);

    try {
      final XFile? file = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
      );
      if (file == null) return; // user cancelled

      final Uint8List bytes = await file.readAsBytes();
      if (!mounted) return;

      await Navigator.of(context).push(
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 300),
          pageBuilder: (_, animation, __) =>
              AnalyzingScreen(imageBytes: bytes, mealType: widget.mealType),
          transitionsBuilder: (_, animation, __, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(cameraErrorMessage(e))),
      );
    } finally {
      if (mounted) setState(() => _isPicking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A1A),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _CircleIconButton(
                    icon: Icons.close_rounded,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  const Text(
                    'Nutrition Scan',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                  _CircleIconButton(
                    icon: _flashOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                    onTap: () => setState(() => _flashOn = !_flashOn),
                  ),
                ],
              ),
            ),
            const Expanded(
              child: Center(
                child: _ScanFrame(),
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'Center the dish inside the frame',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 32),
              child: GestureDetector(
                onTap: _isPicking ? null : _capture,
                child: Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 4),
                  ),
                  child: Center(
                    child: _isPicking
                        ? const SizedBox(
                            width: 26,
                            height: 26,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : Container(
                            width: 60,
                            height: 60,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: 40,
        height: 40,
        decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.black38),
        child: Icon(icon, color: Colors.white, size: 20),
      ),
    );
  }
}

/// Decorative scan-frame brackets only — no live dish-label overlay.
class _ScanFrame extends StatelessWidget {
  const _ScanFrame();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(260, 260),
      painter: _CornerBracketsPainter(color: AppColors.primary),
    );
  }
}

class _CornerBracketsPainter extends CustomPainter {
  _CornerBracketsPainter({required this.color});

  final Color color;
  static const _len = 26.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Top-left
    canvas.drawLine(Offset.zero, const Offset(_len, 0), paint);
    canvas.drawLine(Offset.zero, const Offset(0, _len), paint);
    // Top-right
    canvas.drawLine(Offset(size.width - _len, 0), Offset(size.width, 0), paint);
    canvas.drawLine(Offset(size.width, 0), Offset(size.width, _len), paint);
    // Bottom-left
    canvas.drawLine(Offset(0, size.height - _len), Offset(0, size.height), paint);
    canvas.drawLine(Offset(0, size.height), Offset(_len, size.height), paint);
    // Bottom-right
    canvas.drawLine(
      Offset(size.width - _len, size.height),
      Offset(size.width, size.height),
      paint,
    );
    canvas.drawLine(
      Offset(size.width, size.height - _len),
      Offset(size.width, size.height),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _CornerBracketsPainter oldDelegate) => oldDelegate.color != color;
}
