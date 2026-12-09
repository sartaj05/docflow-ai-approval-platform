import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/collaboration/data/collaboration_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('loads timeline and posts mention-aware discussion comments', () async {
    final client = _FakeHttpClient((request) {
      if (request.method == 'GET') {
        expect(request.url.path, '/api/v1/requests/42/timeline/');
        return http.Response(
          jsonEncode([
            {
              'timestamp': '2026-12-09T10:00:00Z',
              'activity_type': 'discussion',
              'title': 'Discussion comment added',
              'description': 'Please review @alex',
              'actor': 'Reviewer',
              'badge': 'comment',
              'meta': {
                'mentioned': ['alex'],
              },
            },
          ]),
          200,
        );
      }
      expect(request.method, 'POST');
      expect(request.url.path, '/api/v1/requests/42/discussion/comments/');
      expect(jsonDecode((request as http.Request).body), {
        'message': 'Please review @alex',
      });
      return http.Response(
        jsonEncode({
          'id': 8,
          'parent_id': null,
          'message': 'Please review @alex',
          'is_deleted': false,
          'author': 'Reviewer',
          'mentioned_users': ['alex'],
          'created_at': '2026-12-09T10:00:00Z',
        }),
        201,
      );
    });
    final repository = CollaborationRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    final timeline = await repository.fetchTimeline(42);
    final comment = await repository.addComment(
      requestId: 42,
      message: 'Please review @alex',
    );

    expect(timeline.single.title, 'Discussion comment added');
    expect(timeline.single.meta['mentioned'], ['alex']);
    expect(comment.mentionedUsers, ['alex']);
  });
}

class _FakeHttpClient extends http.BaseClient {
  _FakeHttpClient(this._handler);

  final http.Response Function(http.BaseRequest request) _handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = _handler(request);
    return http.StreamedResponse(
      Stream<List<int>>.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
      request: request,
    );
  }
}
