import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';

class ApiException implements Exception {
  const ApiException({required this.statusCode, required this.message});

  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = baseUrl ?? AppConfig.apiBaseUrl;

  final http.Client _client;
  final String _baseUrl;

  Future<Map<String, dynamic>> issueToken({
    required String username,
    required String password,
  }) async {
    final basicCredentials = base64Encode(utf8.encode('$username:$password'));
    final response = await _client.post(
      _endpoint('auth/token/'),
      headers: {
        'Accept': 'application/json',
        'Authorization': 'Basic $basicCredentials',
      },
    );

    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> fetchProfile(String token) async {
    final response = await _client.get(
      _endpoint('profile/'),
      headers: _tokenHeaders(token),
    );

    return _decodeMap(response);
  }

  Future<void> revokeToken(String token) async {
    final response = await _client.delete(
      _endpoint('auth/token/'),
      headers: _tokenHeaders(token),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _exceptionFrom(response);
    }
  }

  Uri _endpoint(String path) {
    final base = _baseUrl.endsWith('/') ? _baseUrl : '$_baseUrl/';
    final relativePath = path.startsWith('/') ? path.substring(1) : path;
    return Uri.parse('$base$relativePath');
  }

  Map<String, String> _tokenHeaders(String token) => {
    'Accept': 'application/json',
    'Authorization': 'Token $token',
  };

  Map<String, dynamic> _decodeMap(http.Response response) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _exceptionFrom(response);
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw ApiException(
        statusCode: response.statusCode,
        message: 'The server returned an unexpected response.',
      );
    }

    return decoded;
  }

  ApiException _exceptionFrom(http.Response response) {
    var message = 'Request failed with status ${response.statusCode}.';

    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final detail = decoded['detail'];
        if (detail is String && detail.trim().isNotEmpty) {
          message = detail;
        }
      }
    } on FormatException {
      // Keep the status-based fallback for non-JSON responses.
    }

    return ApiException(statusCode: response.statusCode, message: message);
  }
}
