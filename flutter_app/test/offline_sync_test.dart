import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/core/storage/offline_sync_queue.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('coalesces pending writes and replays them', () async {
    final store = _MemoryStore();
    final queue = OfflineSyncQueue(store: store);
    await queue.enqueue(
      method: 'PATCH',
      endpoint: 'requests/7/',
      payload: {'title': 'First'},
    );
    await queue.enqueue(
      method: 'PATCH',
      endpoint: 'requests/7/',
      payload: {'title': 'Latest'},
    );

    final pending = await queue.pending();
    expect(pending, hasLength(1));
    expect(pending.single.payload['title'], 'Latest');

    final summary = await queue.flush((mutation) async {
      expect(mutation.endpoint, 'requests/7/');
      return {'id': 7};
    });

    expect(summary.processed, 1);
    expect(summary.remaining, 0);
  });

  test('marks conflicts and supports server-wins resolution', () async {
    final store = _MemoryStore();
    final queue = OfflineSyncQueue(store: store);
    final mutation = await queue.enqueue(
      method: 'PATCH',
      endpoint: 'requests/7/',
      payload: {'title': 'Offline edit'},
    );

    final summary = await queue.flush((_) async {
      throw const ApiException(statusCode: 409, message: 'Request changed on server.');
    });

    expect(summary.conflicts, 1);
    expect((await queue.pending()).single.state, OfflineMutationState.conflict);
    await queue.resolveConflict(mutation.id, strategy: 'server_wins');
    expect(await queue.pending(), isEmpty);
  });
}

class _MemoryStore implements OfflineKeyValueStore {
  String? value;

  @override
  Future<String?> read(String key) async => value;

  @override
  Future<void> write(String key, String nextValue) async {
    value = jsonEncode(jsonDecode(nextValue));
  }
}
