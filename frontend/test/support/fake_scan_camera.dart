import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:nutrix/services/scan_camera.dart';

import 'tiny_image.dart';

/// A camera for widget tests: no platform channel, records what was asked.
class FakeScanCamera implements ScanCamera {
  FakeScanCamera({this.problem, this.cameras = 2, this.torchWorks = true, Uint8List? photo})
    : photo = photo ?? tinyPng;

  /// When set, [start] fails with this problem.
  ScanCameraProblem? problem;
  int cameras;
  bool torchWorks;
  final Uint8List photo;

  bool _open = false;
  bool? torch;
  int starts = 0;
  int closes = 0;
  int flips = 0;
  int pictures = 0;

  @override
  bool get isReady => _open;

  @override
  bool get canFlip => cameras > 1;

  @override
  Future<void> start() async {
    starts++;
    if (problem != null) throw ScanCameraException(problem!);
    _open = true;
  }

  @override
  Widget buildPreview() => const ColoredBox(key: Key('fake-preview'), color: Color(0xFF553311));

  @override
  Future<void> setTorch(bool on) async {
    if (!torchWorks) throw ScanCameraException(ScanCameraProblem.failed, 'no torch');
    torch = on;
  }

  @override
  Future<Uint8List> takePicture() async {
    pictures++;
    return photo;
  }

  @override
  Future<void> flip() async => flips++;

  @override
  Future<void> close() async {
    if (_open) closes++;
    _open = false;
    torch = null;
  }
}
