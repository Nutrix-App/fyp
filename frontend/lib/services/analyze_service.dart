import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../config/api_config.dart';
import '../models/analysis_result.dart';
import 'auth_service.dart' show AuthException;

/// Talks to ml_service's `POST /analyze` (Python/FastAPI) — the
/// classify -> segment -> plate-detect -> nutrition pipeline. Called
/// directly from the app (not proxied through the Node backend — see
/// CLAUDE.md's "Camera/Log Flow -> ml_service Connect" section). No
/// Bearer token: ml_service has no auth of its own. Reuses
/// [AuthException] (message + statusCode) like every other service in
/// this app, even though this call isn't auth-related — it's the
/// established "an API call failed" exception, not an auth-specific one.
class AnalyzeService {
  AnalyzeService({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = baseUrl ?? ApiConfig.mlServiceBaseUrl;

  final http.Client _client;
  final String _baseUrl;

  Future<AnalysisResult> analyzeImage(Uint8List imageBytes) async {
    final uri = Uri.parse('$_baseUrl/analyze');
    // contentType must be set explicitly — MultipartFile.fromBytes()
    // otherwise defaults to application/octet-stream, which fails
    // ml_service's `content_type.startswith("image/")` check on every
    // single request regardless of the actual image bytes (found via
    // live browser-driven testing, not caught by mocked unit tests).
    final request = http.MultipartRequest('POST', uri)
      ..files.add(
        http.MultipartFile.fromBytes(
          'file',
          imageBytes,
          filename: 'photo.jpg',
          contentType: MediaType('image', 'jpeg'),
        ),
      );

    http.Response response;
    try {
      final streamed = await _client.send(request).timeout(const Duration(seconds: 30));
      response = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw const AuthException('The analysis is taking too long. Please try again.');
    } on http.ClientException {
      throw const AuthException(
        'Could not reach the analysis server. Check your connection and try again.',
      );
    }

    Map<String, dynamic> json;
    try {
      json = response.body.isEmpty ? const {} : jsonDecode(response.body) as Map<String, dynamic>;
    } on FormatException {
      throw const AuthException('Unexpected response from the analysis server. Please try again.');
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return AnalysisResult.fromJson(json);
    }

    throw AuthException(_errorMessage(json), statusCode: response.statusCode);
  }

  /// FastAPI's HTTPException defaults to `{"detail": "..."}` — a
  /// different shape than the Node backend's `{"message": "...", ...}`.
  String _errorMessage(Map<String, dynamic> json) {
    final detail = json['detail'];
    if (detail is String) return detail;
    return json['message'] as String? ?? 'Could not analyze this photo. Please try again.';
  }
}
