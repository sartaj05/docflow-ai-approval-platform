import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../network/api_client.dart';

abstract class OfflineKeyValueStore {
  Future<String?> read(String key);

  Future<void> write(String key, String value);
}

class SecureOfflineKeyValueStore implements OfflineKeyValueStore {
  SecureOfflineKeyValueStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
}

class OfflineMutation {
  OfflineMutation({
    required this.id,
    required this.method,
    required this.endpoint,
    required this.payload,
    required this.enqueuedAt,
    this.baseUpdatedAt,
    this.attempts = 0,
    this.state = OfflineMutationState.pending,
    this.conflict = const <String, dynamic>{},
  });

  final String id;
  final String method;
  final String endpoint;
  final Map<String, dynamic> payload;
  final DateTime enqueuedAt;
  final String? baseUpdatedAt;
  final int attempts;
  final String state;
  final Map<String, dynamic> conflict;

  Map<String, dynamic> toJson() => {
    'id': id,
    'method': method,
    'endpoint': endpoint,
    'payload': payload,
    'enqueued_at': enqueuedAt.toUtc().toIso8601String(),
    'base_updated_at': baseUpdatedAt,
    'attempts': attempts,
    'state': state,
    'conflict': conflict,
  };

  factory OfflineMutation.fromJson(Map<String, dynamic> json) {
    return OfflineMutation(
      id: '${json['id'] ?? ''}',
      method: '${json['method'] ?? 'PATCH'}',
      endpoint: '${json['endpoint'] ?? ''}',
      payload: _asMap(json['payload']),
      enqueuedAt:
          DateTime.tryParse('${json['enqueued_at'] ?? ''}') ?? DateTime.now(),
      baseUpdatedAt: json['base_updated_at'] as String?,
      attempts: _asInt(json['attempts']),
      state: '${json['state'] ?? OfflineMutationState.pending}',
      conflict: _asMap(json['conflict']),
    );
  }

  OfflineMutation copyWith({
    int? attempts,
    String? state,
    Map<String, dynamic>? conflict,
    Map<String, dynamic>? payload,
  }) {
    return OfflineMutation(
      id: id,
      method: method,
      endpoint: endpoint,
      payload: payload ?? this.payload,
      enqueuedAt: enqueuedAt,
      baseUpdatedAt: baseUpdatedAt,
      attempts: attempts ?? this.attempts,
      state: state ?? this.state,
      conflict: conflict ?? this.conflict,
    );
  }
}

abstract final class OfflineMutationState {
  static const pending = 'PENDING';
  static const conflict = 'CONFLICT';
}

class OfflineSyncSummary {
  const OfflineSyncSummary({
    required this.processed,
    required this.conflicts,
    required this.remaining,
  });

  final int processed;
  final int conflicts;
  final int remaining;
}

typedef OfflineMutationExecutor = Future<Map<String, dynamic>> Function(
  OfflineMutation mutation,
);

class OfflineSyncQueue {
  OfflineSyncQueue({
    OfflineKeyValueStore? store,
    this.storageKey = 'docflow.offline.mutations',
  }) : _store = store ?? SecureOfflineKeyValueStore();

  final OfflineKeyValueStore _store;
  final String storageKey;

  Future<List<OfflineMutation>> pending() async {
    final raw = await _store.read(storageKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(OfflineMutation.fromJson)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<OfflineMutation> enqueue({
    required String method,
    required String endpoint,
    required Map<String, dynamic> payload,
    String? baseUpdatedAt,
  }) async {
    final items = (await pending()).toList();
    final now = DateTime.now().toUtc();
    final replacementIndex = items.indexWhere(
      (item) =>
          item.method == method &&
          item.endpoint == endpoint &&
          item.state == OfflineMutationState.pending,
    );
    final mutation = OfflineMutation(
      id: '${now.microsecondsSinceEpoch}',
      method: method,
      endpoint: endpoint,
      payload: payload,
      enqueuedAt: now,
      baseUpdatedAt: baseUpdatedAt,
    );
    if (replacementIndex >= 0) {
      items[replacementIndex] = mutation;
    } else {
      items.add(mutation);
    }
    await _save(items);
    return mutation;
  }

  Future<void> remove(String id) async {
    final items = await pending();
    await _save(items.where((item) => item.id != id).toList());
  }

  Future<OfflineMutation?> resolveConflict(
    String id, {
    required String strategy,
    Map<String, dynamic>? manualPayload,
  }) async {
    final items = (await pending()).toList();
    final index = items.indexWhere((item) => item.id == id);
    if (index < 0) return null;
    if (strategy == 'server_wins') {
      items.removeAt(index);
      await _save(items);
      return null;
    }
    if (strategy != 'local_wins' && strategy != 'manual') {
      throw ArgumentError('Unsupported conflict strategy: $strategy');
    }
    final updated = items[index].copyWith(
      state: OfflineMutationState.pending,
      conflict: const {},
      payload: strategy == 'manual'
          ? manualPayload ?? items[index].payload
          : null,
    );
    items[index] = updated;
    await _save(items);
    return updated;
  }

  Future<OfflineSyncSummary> flush(OfflineMutationExecutor executor) async {
    final items = (await pending()).toList();
    var processed = 0;
    var conflicts = 0;
    for (var index = 0; index < items.length; index++) {
      final item = items[index];
      if (item.state != OfflineMutationState.pending) continue;
      try {
        await executor(item);
        items.removeAt(index);
        index--;
        processed++;
      } on ApiException catch (error) {
        if (error.statusCode == 409 || error.statusCode == 412) {
          items[index] = item.copyWith(
            attempts: item.attempts + 1,
            state: OfflineMutationState.conflict,
            conflict: {
              'status_code': error.statusCode,
              'message': error.message,
            },
          );
          conflicts++;
        } else {
          items[index] = item.copyWith(attempts: item.attempts + 1);
        }
      } catch (_) {
        items[index] = item.copyWith(attempts: item.attempts + 1);
      }
    }
    await _save(items);
    return OfflineSyncSummary(
      processed: processed,
      conflicts: conflicts,
      remaining: items.length,
    );
  }

  Future<void> _save(List<OfflineMutation> items) {
    return _store.write(storageKey, jsonEncode(items.map((item) => item.toJson()).toList()));
  }
}

class OfflineUpload {
  const OfflineUpload({
    required this.id,
    required this.requestId,
    required this.fileName,
    required this.bytes,
    required this.enqueuedAt,
    this.attempts = 0,
  });

  final String id;
  final int requestId;
  final String fileName;
  final Uint8List bytes;
  final DateTime enqueuedAt;
  final int attempts;

  Map<String, dynamic> toJson() => {
    'id': id,
    'request_id': requestId,
    'file_name': fileName,
    'bytes': base64Encode(bytes),
    'enqueued_at': enqueuedAt.toUtc().toIso8601String(),
    'attempts': attempts,
  };

  factory OfflineUpload.fromJson(Map<String, dynamic> json) {
    return OfflineUpload(
      id: '${json['id'] ?? ''}',
      requestId: _asInt(json['request_id']),
      fileName: '${json['file_name'] ?? 'document'}',
      bytes: base64Decode('${json['bytes'] ?? ''}'),
      enqueuedAt: DateTime.tryParse('${json['enqueued_at'] ?? ''}') ?? DateTime.now(),
      attempts: _asInt(json['attempts']),
    );
  }
}

class OfflineUploadQueue {
  OfflineUploadQueue({
    OfflineKeyValueStore? store,
    this.storageKey = 'docflow.offline.uploads',
  }) : _store = store ?? SecureOfflineKeyValueStore();

  final OfflineKeyValueStore _store;
  final String storageKey;

  Future<List<OfflineUpload>> pending() async {
    final raw = await _store.read(storageKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      return decoded is List
          ? decoded.whereType<Map<String, dynamic>>().map(OfflineUpload.fromJson).toList(growable: false)
          : const [];
    } catch (_) {
      return const [];
    }
  }

  Future<OfflineUpload> enqueue({
    required int requestId,
    required String fileName,
    required Uint8List bytes,
  }) async {
    final uploads = (await pending()).toList();
    final upload = OfflineUpload(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      requestId: requestId,
      fileName: fileName,
      bytes: bytes,
      enqueuedAt: DateTime.now(),
    );
    uploads.add(upload);
    await _save(uploads);
    return upload;
  }

  Future<void> remove(String id) async {
    await _save((await pending()).where((item) => item.id != id).toList());
  }

  Future<void> _save(List<OfflineUpload> uploads) {
    return _store.write(storageKey, jsonEncode(uploads.map((item) => item.toJson()).toList()));
  }
}

Map<String, dynamic> _asMap(Object? value) {
  return value is Map
      ? value.map((key, value) => MapEntry('$key', value))
      : <String, dynamic>{};
}

int _asInt(Object? value) => value is int ? value : int.tryParse('$value') ?? 0;
