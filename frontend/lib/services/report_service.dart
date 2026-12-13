import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import 'auth_service.dart' show AuthException;

/// Which period an Export Report covers (backend `period` values).
enum ReportPeriod {
  week('week', 'Last 7 days', 'Every day you logged this week'),
  month('month', 'Last 30 days', 'Needs 30 days of meal history'),
  year('year', 'Last 12 months', 'Needs a year of meal history');

  const ReportPeriod(this.apiValue, this.label, this.hint);
  final String apiValue;
  final String label;
  final String hint;
}

/// A downloaded report PDF.
class ReportFile {
  const ReportFile({required this.bytes, required this.fileName});
  final Uint8List bytes;
  final String fileName;
}

/// Diet report (backend `routes/reportRoutes.js`): the PDF itself, or the
/// same PDF emailed to the account's own address. Same pattern as the other
/// services: injectable [http.Client], Bearer token, [AuthException] with the
/// HTTP status. A too-short meal history comes back as 422 with a message
/// that can be shown as is.
class ReportService {
  ReportService({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = baseUrl ?? ApiConfig.baseUrl;

  final http.Client _client;
  final String _baseUrl;

  // Building a yearly PDF can take a moment.
  static const _timeout = Duration(seconds: 60);

  Future<ReportFile> downloadReport({required String token, required ReportPeriod period}) async {
    final response = await _send(
      http.Request('GET', Uri.parse('$_baseUrl/api/reports/export?period=${period.apiValue}')),
      token,
    );
    if (response.statusCode != 200) throw _error(response);
    final type = response.headers['content-type'] ?? '';
    if (!type.startsWith('application/pdf')) {
      throw const AuthException('Unexpected server response. Please try again.');
    }
    return ReportFile(
      bytes: response.bodyBytes,
      fileName: _fileNameFrom(response.headers['content-disposition']) ?? 'NutriX_Report_${period.apiValue}.pdf',
    );
  }

  /// Emails the report; returns the address it went to.
  Future<String> emailReport({required String token, required ReportPeriod period}) async {
    final request = http.Request('POST', Uri.parse('$_baseUrl/api/reports/email'))
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode({'period': period.apiValue});
    final response = await _send(request, token);
    if (response.statusCode != 200) throw _error(response);
    final json = _decode(response.body);
    return (json['email'] as String?) ?? '';
  }

  Future<http.Response> _send(http.Request request, String token) async {
    request.headers['Authorization'] = 'Bearer $token';
    try {
      return await http.Response.fromStream(await _client.send(request).timeout(_timeout));
    } on TimeoutException {
      throw const AuthException('The request timed out. Please try again.');
    } on http.ClientException {
      throw const AuthException('Could not connect to the server. Check your connection and try again.');
    }
  }

  Map<String, dynamic> _decode(String body) {
    try {
      final json = body.isEmpty ? null : jsonDecode(body);
      return json is Map<String, dynamic> ? json : const {};
    } on FormatException {
      return const {};
    }
  }

  AuthException _error(http.Response response) {
    final json = _decode(response.body);
    final errors = json['errors'];
    final firstError = errors is List && errors.isNotEmpty && errors.first is Map ? errors.first['msg'] : null;
    return AuthException(
      (json['message'] as String?) ?? (firstError as String?) ?? 'Could not create your report. Please try again.',
      statusCode: response.statusCode,
    );
  }

  static String? _fileNameFrom(String? disposition) {
    if (disposition == null) return null;
    return RegExp(r'filename="([^"]+)"').firstMatch(disposition)?.group(1);
  }
}
