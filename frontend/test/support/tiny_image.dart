import 'dart:convert';
import 'dart:typed_data';

/// A real 1x1 PNG, so widgets that show it (MemoryImage) can decode it.
final Uint8List tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);
