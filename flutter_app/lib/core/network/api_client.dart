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

  Future<Map<String, dynamic>> fetchRequests({
    required String token,
    int page = 1,
    String? status,
    String? category,
    String? priority,
    String? query,
  }) async {
    final queryParameters = <String, String>{'page': '$page'};
    _addQueryParameter(queryParameters, 'status', status);
    _addQueryParameter(queryParameters, 'category', category);
    _addQueryParameter(queryParameters, 'priority', priority);
    _addQueryParameter(queryParameters, 'q', query);

    final response = await _client.get(
      _endpoint('requests/', queryParameters: queryParameters),
      headers: _tokenHeaders(token),
    );

    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> fetchRequest({
    required String token,
    required int id,
  }) async {
    final response = await _client.get(
      _endpoint('requests/$id/'),
      headers: _tokenHeaders(token),
    );

    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchWorkflows(String token) async {
    final response = await _client.get(
      _endpoint('workflows/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<List<Map<String, dynamic>>> fetchDepartments(String token) async {
    final response = await _client.get(
      _endpoint('departments/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createRequest({
    required String token,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.post(
      _endpoint('requests/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> updateRequest({
    required String token,
    required int id,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.patch(
      _endpoint('requests/$id/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> submitRequest({
    required String token,
    required int id,
  }) async {
    final response = await _client.post(
      _endpoint('requests/$id/submit/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> cancelRequest({
    required String token,
    required int id,
  }) async {
    final response = await _client.post(
      _endpoint('requests/$id/cancel/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchApprovalInbox(String token) async {
    final response = await _client.get(
      _endpoint('inbox/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> performApprovalAction({
    required String token,
    required int stepId,
    required String action,
    required String comment,
  }) async {
    final response = await _client.post(
      _endpoint('approval-steps/$stepId/$action/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({'comment': comment}),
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

  Uri _endpoint(String path, {Map<String, String>? queryParameters}) {
    final base = _baseUrl.endsWith('/') ? _baseUrl : '$_baseUrl/';
    final relativePath = path.startsWith('/') ? path.substring(1) : path;
    return Uri.parse(
      '$base$relativePath',
    ).replace(queryParameters: queryParameters);
  }

  void _addQueryParameter(
    Map<String, String> parameters,
    String name,
    String? value,
  ) {
    final normalized = value?.trim();
    if (normalized != null && normalized.isNotEmpty) {
      parameters[name] = normalized;
    }
  }

  Map<String, String> _tokenHeaders(String token) => {
    'Accept': 'application/json',
    'Authorization': 'Token $token',
  };

  Map<String, String> _jsonTokenHeaders(String token) => {
    ..._tokenHeaders(token),
    'Content-Type': 'application/json',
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

  List<Map<String, dynamic>> _decodeList(http.Response response) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _exceptionFrom(response);
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! List) {
      throw ApiException(
        statusCode: response.statusCode,
        message: 'The server returned an unexpected list response.',
      );
    }

    return decoded.whereType<Map<String, dynamic>>().toList(growable: false);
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
