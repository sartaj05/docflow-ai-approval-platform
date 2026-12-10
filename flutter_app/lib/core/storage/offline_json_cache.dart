import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class OfflineJsonCache {
  OfflineJsonCache({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  Future<void> write(String key, Map<String, dynamic> value) async {
    unawaited(_write(key, value));
  }

  Future<void> _write(String key, Map<String, dynamic> value) async {
    try {
      await _storage.write(key: key, value: jsonEncode(value));
    } catch (_) {
      // Cache writes must never block a successful online request.
    }
  }

  Future<Map<String, dynamic>?> read(String key) async {
    try {
      final value = await _storage.read(key: key);
      if (value == null || value.isEmpty) return null;
      final decoded = jsonDecode(value);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }
}
