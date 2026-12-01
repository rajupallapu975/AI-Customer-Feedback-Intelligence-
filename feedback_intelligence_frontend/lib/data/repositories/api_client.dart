import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Thin workspace-scoped HTTP client wrapping the FastAPI backend API.
class ApiClient {
  ApiClient({
    required this.baseUrl,
    this.workspaceId = 'ws-default',
    http.Client? httpClient,
  }) : _client = httpClient ?? http.Client();

  final String baseUrl;
  final String workspaceId;
  final http.Client _client;

  Map<String, String> _headers({bool jsonContent = false}) {
    return {
      if (jsonContent) 'Content-Type': 'application/json',
      if (workspaceId.trim().isNotEmpty) 'X-Workspace-Id': workspaceId.trim(),
    };
  }

  Uri _uri(String path, [Map<String, String>? queryParams]) {
    final normalizedBase =
        baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$normalizedBase$normalizedPath').replace(
      queryParameters: queryParams,
    );
  }

  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, String>? queryParams,
  }) async {
    try {
      final response = await _client
          .get(_uri(path, queryParams), headers: _headers())
          .timeout(const Duration(seconds: 20));
      return _decodeJsonMap(response);
    } on ApiException {
      rethrow;
    } catch (err) {
      throw ApiException(
        'Cannot connect to backend at $baseUrl. Start the Python backend server and try again. ($err)',
      );
    }
  }

  Future<String> getText(
    String path, {
    Map<String, String>? queryParams,
  }) async {
    try {
      final response = await _client
          .get(_uri(path, queryParams), headers: _headers())
          .timeout(const Duration(seconds: 20));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException(
          _extractError(response.body, response.statusCode),
          statusCode: response.statusCode,
        );
      }
      return response.body;
    } on ApiException {
      rethrow;
    } catch (err) {
      throw ApiException(
        'Cannot connect to backend at $baseUrl. ($err)',
      );
    }
  }

  Future<Map<String, dynamic>> postJson(
    String path, {
    Map<String, dynamic>? body,
  }) async {
    try {
      final response = await _client
          .post(
            _uri(path),
            headers: _headers(jsonContent: true),
            body: body == null ? null : jsonEncode(body),
          )
          .timeout(const Duration(seconds: 60));
      return _decodeJsonMap(response);
    } on ApiException {
      rethrow;
    } catch (err) {
      throw ApiException(
        'Cannot connect to backend at $baseUrl. ($err)',
      );
    }
  }

  Future<Map<String, dynamic>> putJson(
    String path, {
    required Map<String, dynamic> body,
  }) async {
    try {
      final response = await _client
          .put(
            _uri(path),
            headers: _headers(jsonContent: true),
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 30));
      return _decodeJsonMap(response);
    } on ApiException {
      rethrow;
    } catch (err) {
      throw ApiException(
        'Cannot connect to backend at $baseUrl. ($err)',
      );
    }
  }

  Future<Map<String, dynamic>> patchJson(
    String path, {
    required Map<String, dynamic> body,
  }) async {
    try {
      final response = await _client
          .patch(
            _uri(path),
            headers: _headers(jsonContent: true),
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 20));
      return _decodeJsonMap(response);
    } on ApiException {
      rethrow;
    } catch (err) {
      throw ApiException(
        'Cannot connect to backend at $baseUrl. ($err)',
      );
    }
  }

  Future<Map<String, dynamic>> deleteJson(String path) async {
    try {
      final response = await _client
          .delete(_uri(path), headers: _headers())
          .timeout(const Duration(seconds: 20));
      return _decodeJsonMap(response);
    } on ApiException {
      rethrow;
    } catch (err) {
      throw ApiException(
        'Cannot connect to backend at $baseUrl. ($err)',
      );
    }
  }

  Future<Map<String, dynamic>> uploadMultipartFile(
    String path, {
    required String filename,
    required Uint8List bytes,
    String? mode,
  }) async {
    try {
      final request = http.MultipartRequest('POST', _uri(path));
      request.headers.addAll(_headers());
      if (mode != null) {
        request.fields['mode'] = mode;
      }
      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: filename,
        ),
      );
      final streamed =
          await _client.send(request).timeout(const Duration(seconds: 120));
      final response = await http.Response.fromStream(streamed);
      return _decodeJsonMap(response);
    } on ApiException {
      rethrow;
    } catch (err) {
      throw ApiException(
        'Dataset upload failed while reaching $baseUrl. ($err)',
      );
    }
  }

  Map<String, dynamic> _decodeJsonMap(http.Response response) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _extractError(response.body, response.statusCode),
        statusCode: response.statusCode,
      );
    }
    if (response.body.trim().isEmpty) return const {};
    final decoded = jsonDecode(response.body);
    if (decoded is Map<String, dynamic>) return decoded;
    return {'data': decoded};
  }

  String _extractError(String body, int statusCode) {
    try {
      final parsed = jsonDecode(body);
      if (parsed is Map<String, dynamic>) {
        final detail = parsed['detail'];
        if (detail is String && detail.isNotEmpty) return detail;
        final msg = parsed['message'];
        if (msg is String && msg.isNotEmpty) return msg;
      }
    } catch (_) {}
    return 'Request failed with HTTP $statusCode.';
  }
}
