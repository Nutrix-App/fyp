import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'saved_report.dart';

const _downloads = MethodChannel('nutrix/downloads');

/// Android: the public Downloads folder (MainActivity.kt). iOS: the app's
/// Documents folder, which the Files app shows under On My iPhone > NutriX.
/// Desktop: the Downloads folder.
Future<SavedReport> saveReportBytes(Uint8List bytes, String fileName) async {
  if (Platform.isAndroid) {
    final saved = await _downloads.invokeMapMethod<String, Object?>('saveToDownloads', {
      'name': fileName,
      'bytes': bytes,
      'mimeType': 'application/pdf',
    });
    return SavedReport(
      place: (saved?['folder'] as String?) ?? 'Downloads',
      fileName: (saved?['name'] as String?) ?? fileName,
    );
  }
  if (Platform.isIOS) {
    final file = await _freeFile(await getApplicationDocumentsDirectory(), fileName);
    await file.writeAsBytes(bytes);
    return SavedReport(place: 'Files › On My iPhone › NutriX', fileName: file.uri.pathSegments.last);
  }
  final dir = await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
  final file = await _freeFile(dir, fileName);
  await file.writeAsBytes(bytes);
  return SavedReport(place: dir.uri.pathSegments.where((s) => s.isNotEmpty).last, fileName: file.uri.pathSegments.last);
}

/// [name] in [dir], or "name (1).pdf", "name (2).pdf"... if taken.
Future<File> _freeFile(Directory dir, String name) async {
  final dot = name.lastIndexOf('.');
  final base = dot > 0 ? name.substring(0, dot) : name;
  final ext = dot > 0 ? name.substring(dot) : '';
  var file = File('${dir.path}/$name');
  for (var n = 1; await file.exists(); n++) {
    file = File('${dir.path}/$base ($n)$ext');
  }
  return file;
}
