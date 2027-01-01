import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/keep_screen_on.dart';
import '../services/scan_camera.dart';
import '../utils/camera_errors.dart';
import '../widgets/brand_motion.dart';
import 'analyzing_screen.dart';

/// Makes the camera when no [LogScreen.camera] is given. Widget tests that
/// reach this screen through other screens swap it for a fake (the real
/// plugin only answers outside the test's fake clock).
@visibleForTesting
ScanCamera Function() createScanCamera = PluginScanCamera.new;

/// Picks a photo from the phone's gallery; null when the user backs out.
typedef GalleryPicker = Future<Uint8List?> Function();

Future<Uint8List?> _pickFromGallery() async {
  final file = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
  return file?.readAsBytes();
}

/// Scan Food (approved design, 2026-12-25): the live camera starts as soon
/// as the screen opens. Bottom: Gallery, the shutter, Flip. Top: close and
/// a real torch. Still a single photo -> backend analyze, no live AI
/// overlay (no dish label or kcal on the preview).
class LogScreen extends StatefulWidget {
  const LogScreen({super.key, this.mealType, this.camera, this.pickFromGallery, this.returnPhoto = false});

  /// Confirm & Log's "Add More Food": hand the photo back to the caller
  /// (Navigator.pop with its bytes) instead of opening Analyzing.
  final bool returnPhoto;

  /// Lowercase meal-type key ('breakfast' | 'lunch' | 'dinner' | 'snack')
  /// when this flow was started from a specific Home "Today's Meals" card.
  /// Null for the generic bottom-nav camera FAB. Threaded through to
  /// Confirm & Log so its "Meal Type" selector lands pre-set.
  final String? mealType;

  /// The live camera; tests pass a fake.
  final ScanCamera? camera;

  /// Opens the gallery; tests pass a fake.
  final GalleryPicker? pickFromGallery;

  @override
  State<LogScreen> createState() => _LogScreenState();
}

class _LogScreenState extends State<LogScreen> with WidgetsBindingObserver {
  late final ScanCamera _camera = widget.camera ?? createScanCamera();
  late final GalleryPicker _pickGallery = widget.pickFromGallery ?? _pickFromGallery;

  Future<void>? _starting;
  ScanCameraProblem? _problem;
  bool _flashOn = false;
  bool _busy = false; // taking a photo or opening the gallery
  bool _away = false; // the gallery or the next screen is on top
  bool _showFlashToast = false;
  Timer? _toastTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    keepScreenOn(true);
    _startCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    keepScreenOn(false);
    _toastTimer?.cancel();
    _camera.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      if (!_away && _camera.isReady) {
        _camera.close();
        if (mounted) setState(() => _flashOn = false);
      }
    } else if (state == AppLifecycleState.resumed) {
      if (!_away && mounted) _startCamera();
    }
  }

  Future<void> _startCamera() {
    return _starting ??= _doStart().whenComplete(() => _starting = null);
  }

  Future<void> _doStart() async {
    if (_camera.isReady) return;
    if (mounted) setState(() => _problem = null);
    try {
      await _camera.start();
      if (mounted) setState(() {});
    } on ScanCameraException catch (e) {
      if (mounted) setState(() => _problem = e.problem);
    } catch (_) {
      if (mounted) setState(() => _problem = ScanCameraProblem.failed);
    }
  }

  Future<void> _toggleFlash() async {
    if (!_camera.isReady) return;
    final next = !_flashOn;
    try {
      await _camera.setTorch(next);
      if (!mounted) return;
      _toastTimer?.cancel();
      setState(() {
        _flashOn = next;
        _showFlashToast = next;
      });
      if (next) {
        _toastTimer = Timer(const Duration(milliseconds: 1500), () {
          if (mounted) setState(() => _showFlashToast = false);
        });
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text("Flash isn't available on this camera.")));
    }
  }

  Future<void> _flip() async {
    if (!_camera.isReady || !_camera.canFlip || _busy) return;
    setState(() => _flashOn = false);
    try {
      await _camera.flip();
      if (mounted) setState(() {});
    } on ScanCameraException catch (e) {
      if (mounted) setState(() => _problem = e.problem);
    } catch (_) {
      if (mounted) setState(() => _problem = ScanCameraProblem.failed);
    }
  }

  Future<void> _capture() async {
    if (!_camera.isReady || _busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await _camera.takePicture();
      if (!mounted) return;
      await _openAnalyzing(bytes);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(cameraErrorMessage(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openGallery() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _away = true;
      _flashOn = false;
    });
    // The gallery covers the screen; free the camera (and the torch).
    await _camera.close();
    try {
      final bytes = await _pickGallery();
      if (!mounted) return;
      if (bytes != null) {
        await _openAnalyzing(bytes);
        return;
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(cameraErrorMessage(e, gallery: true))));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _away = false;
        });
        _startCamera();
      }
    }
  }

  /// Opens Analyzing and frees the camera (and the torch) while it is on
  /// top; "Retry" there pops back here and the camera starts again.
  Future<void> _openAnalyzing(Uint8List bytes) async {
    if (widget.returnPhoto) {
      _away = true;
      await _camera.close();
      if (mounted) Navigator.of(context).pop(bytes);
      return;
    }
    _away = true;
    final route = Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (_, animation, __) => AnalyzingScreen(imageBytes: bytes, mealType: widget.mealType),
        transitionsBuilder: (_, animation, __, child) => FadeTransition(opacity: animation, child: child),
      ),
    );
    await _camera.close();
    if (mounted) setState(() => _flashOn = false);
    await route;
    _away = false;
    if (mounted) _startCamera();
  }

  @override
  Widget build(BuildContext context) {
    final ready = _camera.isReady && _problem == null;
    return Scaffold(
      backgroundColor: const Color(0xFF0E0F10),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (ready) KeyedSubtree(key: const Key('scan-preview'), child: _camera.buildPreview()),
          const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x8C000000), Color(0x00000000), Color(0x00000000), Color(0xBF000000)],
                  stops: [0, 0.18, 0.62, 1],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _CircleIconButton(
                        icon: Icons.close_rounded,
                        tooltip: 'Close',
                        onTap: () => Navigator.of(context).pop(),
                      ),
                      const Text(
                        'Scan Food',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                        ),
                      ),
                      _CircleIconButton(
                        key: const Key('scan-flash'),
                        icon: _flashOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                        tooltip: _flashOn ? 'Turn flash off' : 'Turn flash on',
                        highlighted: _flashOn,
                        onTap: ready ? _toggleFlash : null,
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 40,
                  child: AnimatedOpacity(
                    opacity: _showFlashToast ? 1 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: const Center(child: _FlashToast()),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: _problem != null
                        ? _CameraProblemCard(problem: _problem!, onRetry: _startCamera, onGallery: _openGallery)
                        : ready
                        ? const Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _ScanFrame(),
                              SizedBox(height: 22),
                              Text(
                                'Center the dish inside the frame',
                                style: TextStyle(
                                  color: Color(0xE6FFFFFF),
                                  fontSize: 13.5,
                                  shadows: [Shadow(color: Colors.black87, blurRadius: 4)],
                                ),
                              ),
                            ],
                          )
                        : const SizedBox(
                            width: 28,
                            height: 28,
                            child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white70),
                          ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _SideButton(
                        key: const Key('scan-gallery'),
                        label: 'Gallery',
                        icon: Icons.photo_library_rounded,
                        square: true,
                        onTap: _busy ? null : _openGallery,
                      ),
                      _Shutter(busy: _busy, onTap: ready && !_busy ? _capture : null),
                      _SideButton(
                        key: const Key('scan-flip'),
                        label: 'Flip',
                        icon: Icons.cameraswitch_rounded,
                        onTap: ready && _camera.canFlip && !_busy ? _flip : null,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({super.key, required this.icon, required this.tooltip, this.onTap, this.highlighted = false});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: highlighted ? const Color(0xFFF7C873) : Colors.black38,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(
              icon,
              size: 22,
              color: highlighted
                  ? const Color(0xFF1A1D1F)
                  : onTap == null
                  ? Colors.white54
                  : Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

class _FlashToast extends StatelessWidget {
  const _FlashToast();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(16)),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.flash_on_rounded, size: 16, color: Color(0xFFF7C873)),
          SizedBox(width: 6),
          Text('Flash on', style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _SideButton extends StatelessWidget {
  const _SideButton({super.key, required this.label, required this.icon, this.onTap, this.square = false});

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool square;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 72,
          child: Opacity(
            opacity: enabled ? 1 : 0.45,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: const Color(0x2EFFFFFF),
                    borderRadius: BorderRadius.circular(square ? 14 : 26),
                    border: square ? Border.all(color: Colors.white, width: 2) : null,
                  ),
                  child: Icon(icon, color: Colors.white, size: 24),
                ),
                const SizedBox(height: 7),
                Text(
                  label,
                  style: const TextStyle(color: Color(0xEBFFFFFF), fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Shutter extends StatelessWidget {
  const _Shutter({required this.busy, this.onTap});

  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: 'Take photo',
      excludeSemantics: true,
      child: GestureDetector(
        key: const Key('scan-shutter'),
        onTap: onTap,
        child: Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: onTap == null && !busy ? 0.5 : 1), width: 4),
          ),
          child: Center(
            child: busy
                ? const SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                  )
                : Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: onTap == null ? 0.5 : 1),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Shown instead of the preview when the camera can't start; the gallery
/// always works as the other way in.
class _CameraProblemCard extends StatelessWidget {
  const _CameraProblemCard({required this.problem, required this.onRetry, required this.onGallery});

  final ScanCameraProblem problem;
  final VoidCallback onRetry;
  final VoidCallback onGallery;

  String get _message => switch (problem) {
    ScanCameraProblem.permissionDenied =>
      "Camera access is turned off for NutriX. Allow it in your phone's Settings, or choose a photo from your gallery.",
    ScanCameraProblem.noCamera => 'No camera was found on this device. You can choose a photo from your gallery.',
    ScanCameraProblem.failed => 'Could not open the camera. Try again, or choose a photo from your gallery.',
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('scan-camera-problem'),
      margin: const EdgeInsets.symmetric(horizontal: 28),
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
      decoration: BoxDecoration(color: const Color(0xFF1E2226), borderRadius: BorderRadius.circular(22)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.no_photography_rounded, color: Color(0xFFF7C873), size: 34),
          const SizedBox(height: 12),
          Text(
            _message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.4),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onRetry,
                  style: OutlinedButton.styleFrom(overlayColor: Colors.transparent, 
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white38),
                    minimumSize: const Size(0, 46),
                  ),
                  child: const Text('Try again'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  onPressed: onGallery,
                  style: ElevatedButton.styleFrom(overlayColor: Colors.transparent, minimumSize: const Size(0, 46)),
                  child: const Text('Gallery'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Green corner brackets with a scan line moving down and up.
class _ScanFrame extends StatefulWidget {
  const _ScanFrame();

  @override
  State<_ScanFrame> createState() => _ScanFrameState();
}

class _ScanFrameState extends State<_ScanFrame> with SingleTickerProviderStateMixin {
  late final AnimationController _line = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A few passes, then it rests (keeps the phone from working forever).
    if (motionAllowed(context)) {
      if (!_line.isAnimating) _line.repeat(reverse: true, count: 24);
    } else {
      _line.stop();
      _line.value = 0.5;
    }
  }

  @override
  void dispose() {
    _line.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _line,
      builder: (context, _) => CustomPaint(
        size: const Size(280, 280),
        painter: _ScanFramePainter(progress: Curves.easeInOut.transform(_line.value)),
      ),
    );
  }
}

class _ScanFramePainter extends CustomPainter {
  _ScanFramePainter({required this.progress});

  final double progress;
  static const _green = Color(0xFF34C685);
  static const _len = 34.0;
  static const _r = 14.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = _green
      ..strokeWidth = 3.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final w = size.width, h = size.height;
    final corners = Path()
      // top-left
      ..moveTo(0, _len)
      ..lineTo(0, _r)
      ..arcToPoint(const Offset(_r, 0), radius: const Radius.circular(_r))
      ..lineTo(_len, 0)
      // top-right
      ..moveTo(w - _len, 0)
      ..lineTo(w - _r, 0)
      ..arcToPoint(Offset(w, _r), radius: const Radius.circular(_r))
      ..lineTo(w, _len)
      // bottom-right
      ..moveTo(w, h - _len)
      ..lineTo(w, h - _r)
      ..arcToPoint(Offset(w - _r, h), radius: const Radius.circular(_r))
      ..lineTo(w - _len, h)
      // bottom-left
      ..moveTo(_len, h)
      ..lineTo(_r, h)
      ..arcToPoint(Offset(0, h - _r), radius: const Radius.circular(_r))
      ..lineTo(0, h - _len);
    canvas.drawPath(corners, paint);

    final y = 14 + (h - 28) * progress;
    final line = Rect.fromLTWH(10, y - 1, w - 20, 2);
    canvas.drawRect(
      line.inflate(4),
      Paint()
        ..color = _green.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawRect(
      line,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x0034C685), _green, Color(0x0034C685)],
        ).createShader(line),
    );
  }

  @override
  bool shouldRepaint(covariant _ScanFramePainter old) => old.progress != progress;
}
