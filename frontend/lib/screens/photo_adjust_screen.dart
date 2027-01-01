import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Side of the saved profile photo, in pixels (square; shown as a circle).
const int profilePhotoSize = 512;

/// Most the user can zoom in, compared with the photo just filling the circle.
const double maxPhotoZoom = 4;

/// Opens [PhotoAdjustScreen] for [bytes] and returns the square photo the
/// user framed (PNG, [profilePhotoSize] px), or null if they cancelled.
Future<Uint8List?> adjustProfilePhoto(BuildContext context, Uint8List bytes) {
  return Navigator.of(context).push<Uint8List>(
    MaterialPageRoute(fullscreenDialog: true, builder: (_) => PhotoAdjustScreen(bytes: bytes)),
  );
}

/// The part of the photo (in its own pixels) that sits inside a square
/// [viewport] when the photo is drawn at [scale] with its top-left corner at
/// [offset] (viewport coordinates).
Rect photoCropRect({required Offset offset, required double scale, required double viewport}) {
  return Rect.fromLTWH(-offset.dx / scale, -offset.dy / scale, viewport / scale, viewport / scale);
}

/// Keeps the photo covering the whole [viewport]: no empty edge can show.
Offset clampPhotoOffset(Offset offset, {required Size imageSize, required double scale, required double viewport}) {
  final minX = viewport - imageSize.width * scale;
  final minY = viewport - imageSize.height * scale;
  return Offset(offset.dx.clamp(math.min(minX, 0.0), 0.0), offset.dy.clamp(math.min(minY, 0.0), 0.0));
}

/// Draws the framed part of [image] into a [size] x [size] square and
/// returns it as PNG bytes.
Future<Uint8List> renderCroppedPhoto(ui.Image image, Rect crop, {int size = profilePhotoSize}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final out = Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble());
  canvas.drawRect(out, Paint()..color = Colors.white);
  canvas.drawImageRect(image, crop, out, Paint()..filterQuality = FilterQuality.high);
  final picture = recorder.endRecording();
  final result = await picture.toImage(size, size);
  picture.dispose();
  final data = await result.toByteData(format: ui.ImageByteFormat.png);
  result.dispose();
  return data!.buffer.asUint8List();
}

/// Full-screen "Adjust photo": the photo sits behind a round frame, the
/// user drags it to choose what shows (up, down, sideways) and zooms with
/// two fingers or the slider. "Use Photo" returns the framed square.
class PhotoAdjustScreen extends StatefulWidget {
  const PhotoAdjustScreen({super.key, required this.bytes});

  final Uint8List bytes;

  @override
  State<PhotoAdjustScreen> createState() => _PhotoAdjustScreenState();
}

class _PhotoAdjustScreenState extends State<PhotoAdjustScreen> {
  ui.Image? _image;
  bool _failed = false;
  bool _saving = false;

  double _viewport = 0;
  double _zoom = 1;
  Offset _offset = Offset.zero;
  bool _placed = false;

  /// Where the circle's square starts inside the drag area.
  Offset _circleTopLeft = Offset.zero;

  // Gesture start values.
  double _startZoom = 1;
  Offset _startOffset = Offset.zero;
  Offset _startFocal = Offset.zero;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  Future<void> _decode() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      setState(() => _image = frame.image);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  Size get _imageSize => Size(_image!.width.toDouble(), _image!.height.toDouble());

  /// Scale at which the photo's short side just fills the circle.
  double get _baseScale => _viewport / math.min(_imageSize.width, _imageSize.height);

  double get _scale => _baseScale * _zoom;

  /// Centre the photo the first time the frame's size is known.
  void _placeIfNeeded(double viewport) {
    if (_viewport == viewport && _placed) return;
    final wasCentre = _placed ? _cropCentre() : null;
    _viewport = viewport;
    if (wasCentre == null) {
      final s = _scale;
      _offset = Offset((viewport - _imageSize.width * s) / 2, (viewport - _imageSize.height * s) / 2);
    } else {
      // The frame changed size (rotation): keep the same part in the middle.
      _offset = Offset(viewport / 2, viewport / 2) - wasCentre * _scale;
    }
    _offset = _clamp(_offset);
    _placed = true;
  }

  Offset _cropCentre() => photoCropRect(offset: _offset, scale: _scale, viewport: _viewport).center;

  Offset _clamp(Offset offset) =>
      clampPhotoOffset(offset, imageSize: _imageSize, scale: _scale, viewport: _viewport);

  /// Zoom to [zoom] keeping the photo point under [focal] (viewport
  /// coordinates) where it is.
  void _zoomTo(double zoom, Offset focal, {Offset? fromOffset, double? fromZoom}) {
    final z = zoom.clamp(1.0, maxPhotoZoom);
    final startOffset = fromOffset ?? _offset;
    final startZoom = fromZoom ?? _zoom;
    setState(() {
      _zoom = z;
      _offset = _clamp(focal - (focal - startOffset) * (z / startZoom));
    });
  }

  void _onScaleStart(ScaleStartDetails details) {
    _startZoom = _zoom;
    _startOffset = _offset;
    _startFocal = details.localFocalPoint - _circleTopLeft;
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    final z = (_startZoom * details.scale).clamp(1.0, maxPhotoZoom);
    // The photo point that was under the fingers stays under them (pan + pinch).
    final pointInPhoto = (_startFocal - _startOffset) / _startZoom;
    setState(() {
      _zoom = z;
      _offset = _clamp(details.localFocalPoint - _circleTopLeft - pointInPhoto * z);
    });
  }

  Future<void> _usePhoto() async {
    final image = _image;
    if (image == null || _saving) return;
    setState(() => _saving = true);
    try {
      final crop = photoCropRect(offset: _offset, scale: _scale, viewport: _viewport);
      final bytes = await renderCroppedPhoto(image, crop);
      if (mounted) Navigator.of(context).pop(bytes);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't prepare this photo. Please try another one.")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: Row(
                children: [
                  IconButton(
                    key: const Key('photo-adjust-cancel'),
                    tooltip: 'Cancel',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                  const Expanded(
                    child: Text(
                      'Adjust photo',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
            ),
            Expanded(child: _buildFrame()),
            if (_image != null) _buildControls(),
          ],
        ),
      ),
    );
  }

  Widget _buildFrame() {
    if (_failed) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            "This photo couldn't be opened. Please choose another one.",
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, fontSize: 15),
          ),
        ),
      );
    }
    if (_image == null) {
      return const Center(child: CircularProgressIndicator(color: Colors.white));
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = math.max(
          120.0,
          math.min(constraints.maxWidth - 48, math.min(constraints.maxHeight - 24, 360.0)),
        );
        _placeIfNeeded(viewport);
        _circleTopLeft = Offset((constraints.maxWidth - viewport) / 2, (constraints.maxHeight - viewport) / 2);
        final s = _scale;
        return GestureDetector(
          key: const Key('photo-adjust-frame'),
          behavior: HitTestBehavior.opaque,
          onScaleStart: _onScaleStart,
          onScaleUpdate: _onScaleUpdate,
          onDoubleTap: () => _zoomTo(_zoom > 1.01 ? 1 : 2, Offset(viewport / 2, viewport / 2)),
          child: SizedBox.expand(
            child: CustomPaint(
              painter: _FramePainter(
                image: _image!,
                imageRect: Rect.fromLTWH(
                  _circleTopLeft.dx + _offset.dx,
                  _circleTopLeft.dy + _offset.dy,
                  _imageSize.width * s,
                  _imageSize.height * s,
                ),
                circle: _circleTopLeft & Size.square(viewport),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildControls() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Drag to move the photo. Pinch or use the slider to zoom.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.photo_size_select_small_rounded, color: Colors.white70, size: 20),
              Expanded(
                child: Slider(
                  key: const Key('photo-adjust-zoom'),
                  value: _zoom,
                  min: 1,
                  max: maxPhotoZoom,
                  activeColor: AppColors.primaryOnDark,
                  inactiveColor: Colors.white24,
                  // The frame's size is only known after layout, so read it here.
                  onChanged: (value) => _zoomTo(value, Offset(_viewport / 2, _viewport / 2)),
                ),
              ),
              const Icon(Icons.photo_size_select_large_rounded, color: Colors.white70, size: 24),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _saving ? null : () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(overlayColor: Colors.transparent, 
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white38),
                    minimumSize: const Size(64, 50),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  key: const Key('photo-adjust-use'),
                  onPressed: _saving ? null : _usePhoto,
                  style: ElevatedButton.styleFrom(overlayColor: Colors.transparent, 
                    backgroundColor: AppColors.primaryOnDark,
                    foregroundColor: const Color(0xFF0B1210),
                    minimumSize: const Size(64, 50),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.4, color: Color(0xFF0B1210)),
                        )
                      : const Text('Use Photo', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Paints the whole photo, dims everything outside the circle and draws
/// the circle's edge: inside the circle is exactly what the avatar shows.
class _FramePainter extends CustomPainter {
  _FramePainter({required this.image, required this.imageRect, required this.circle});

  final ui.Image image;
  final Rect imageRect;
  final Rect circle;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    canvas.save();
    canvas.clipRect(area);
    canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      imageRect,
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.restore();
    final outside = Path.combine(PathOperation.difference, Path()..addRect(area), Path()..addOval(circle));
    canvas.drawPath(outside, Paint()..color = Colors.black.withValues(alpha: 0.62));
    canvas.drawOval(
      circle.deflate(1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_FramePainter old) =>
      old.image != image || old.imageRect != imageRect || old.circle != circle;
}
