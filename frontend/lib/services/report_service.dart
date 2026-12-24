import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueChanged;
import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import 'auth_service.dart' show AuthException;

/// Which period an Export Report covers (backend `period` values).
enum ReportPeriod {
  week('week', 'Last 7 days', 'Every day you logged this week'),
  month('month', 'Last 30 days', 'Up to 30 days of your meals'),
  year('year', 'Last 12 months', 'Up to a year of your meals');

  const ReportPeriod(this.apiValue, this.label, this.hint);
  final String apiValue;
  final String label;
  final String hint;
}

/// A downloaded report PDF.
class ReportFile {
  const ReportFile({required this.bytes, required this.fileName, this.notice});
  final Uint8List bytes;
  final String fileName;

  /// Set when the meal history is shorter than the period: the report still
  /// came, and this says how many days it covers.
  final String? notice;
}

/// An emailed report: the address, and the same short-history note.
class EmailedReport {
  const EmailedReport({required this.email, this.notice});
  final String email;
  final String? notice;
}

/// Diet report (backend `routes/reportRoutes.js`): the PDF itself, or the
/// same PDF emailed to the account's own address. Same pattern as the other
/// services: injectable [http.Client], Bearer token, [AuthException] with the
/// HTTP status. A meal history shorter than the period still gives a report,
/// with a note (`X-Report-Notice` header / `notice` field) to show the user.
class ReportService {
  ReportService({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = baseUrl ?? ApiConfig.baseUrl;

  final http.Client _client;
  final String _baseUrl;

  // Building a yearly PDF can take a moment.
  static const _timeout = Duration(seconds: 60);

  /// [onProgress] gets 0..1 as the PDF's bytes arrive (only when the server
  /// says how big it is).
  Future<ReportFile> downloadReport({
    required String token,
    required ReportPeriod period,
    ValueChanged<double>? onProgress,
  }) async {
    final response = await _send(
      http.Request('GET', Uri.parse('$_baseUrl/api/reports/export?period=${period.apiValue}')),
      token,
      onProgress: onProgress,
    );
    if (response.statusCode != 200) throw _error(response);
    final type = response.headers['content-type'] ?? '';
    if (!type.startsWith('application/pdf')) {
      throw const AuthException('Unexpected server response. Please try again.');
    }
    return ReportFile(
      bytes: response.bodyBytes,
      fileName: _fileNameFrom(response.headers['content-disposition']) ?? 'NutriX_Report_${period.apiValue}.pdf',
      notice: _noticeFrom(response.headers['x-report-notice']),
    );
  }

  /// Emails the report to the account's own address.
  Future<EmailedReport> emailReport({required String token, required ReportPeriod period}) async {
    final request = http.Request('POST', Uri.parse('$_baseUrl/api/reports/email'))
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode({'period': period.apiValue});
    final response = await _send(request, token);
    if (response.statusCode != 200) throw _error(response);
    final json = _decode(response.body);
    final notice = json['notice'];
    return EmailedReport(
      email: (json['email'] as String?) ?? '',
      notice: notice is String && notice.isNotEmpty ? notice : null,
    );
  }

  static String? _noticeFrom(String? header) {
    if (header == null || header.isEmpty) return null;
    try {
      return Uri.decodeComponent(header);
    } on ArgumentError {
      return header;
    }
  }

  Future<http.Response> _send(http.Request request, String token, {ValueChanged<double>? onProgress}) async {
    request.headers['Authorization'] = 'Bearer $token';
    try {
      final streamed = await _client.send(request).timeout(_timeout);
      final total = streamed.contentLength;
      if (onProgress == null || total == null || total <= 0) return await http.Response.fromStream(streamed);
      final bytes = BytesBuilder(copy: false);
      await streamed.stream.forEach((chunk) {
        bytes.add(chunk);
        onProgress((bytes.length / total).clamp(0.0, 1.0));
      }).timeout(_timeout);
      return http.Response.bytes(
        bytes.takeBytes(),
        streamed.statusCode,
        request: streamed.request,
        headers: streamed.headers,
        isRedirect: streamed.isRedirect,
        persistentConnection: streamed.persistentConnection,
        reasonPhrase: streamed.reasonPhrase,
      );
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
