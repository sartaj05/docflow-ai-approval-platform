import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/auth/data/auth_repository.dart';
import 'package:docflow_flutter/features/admin/data/admin_repository.dart';
import 'package:docflow_flutter/features/admin/presentation/workflow_management_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('uses workflow management and revision endpoints', () async {
    final calls = <String>[];
    final client = _FakeHttpClient((request) {
      calls.add('${request.method} ${request.url.path}');
      expect(request.headers['authorization'], 'Token session-token');
      if (request.url.path.endsWith('/revisions/')) {
        return http.Response(jsonEncode([]), 200);
      }
      if (request.url.path.endsWith('/publish/')) {
        return http.Response(jsonEncode({'revision_number': 3}), 200);
      }
      if (request.url.path.endsWith('/rollback/')) {
        expect(jsonDecode((request as http.Request).body), {'revision_id': 2});
        return http.Response(jsonEncode({'draft_revision_id': 4}), 200);
      }
      return http.Response(jsonEncode([]), 200);
    });
    final apiClient = ApiClient(
      client: client,
      baseUrl: 'http://localhost/api/v1',
    );

    await apiClient.fetchManagedWorkflows('session-token');
    await apiClient.fetchWorkflowRevisions(
      token: 'session-token',
      workflowId: 9,
    );
    await apiClient.publishWorkflow(token: 'session-token', workflowId: 9);
    await apiClient.rollbackWorkflow(
      token: 'session-token',
      workflowId: 9,
      revisionId: 2,
    );

    expect(calls, [
      'GET /api/v1/workflows/manage/',
      'GET /api/v1/workflows/manage/9/revisions/',
      'POST /api/v1/workflows/manage/9/publish/',
      'POST /api/v1/workflows/manage/9/rollback/',
    ]);
  });

  testWidgets('renders workflow versions and revision history', (tester) async {
    final client = _FakeHttpClient((request) {
      if (request.url.path.endsWith('/revisions/')) {
        return http.Response(
          jsonEncode([
            {
              'id': 11,
              'revision_number': 2,
              'status': 'PUBLISHED',
              'created_by_id': 7,
              'published_at': '2026-12-09T12:00:00Z',
              'created_at': '2026-12-09T12:00:00Z',
            },
            {
              'id': 10,
              'revision_number': 1,
              'status': 'ARCHIVED',
              'created_by_id': 7,
              'published_at': null,
              'created_at': '2026-12-08T12:00:00Z',
            },
          ]),
          200,
        );
      }
      return http.Response(
        jsonEncode([
          {
            'id': 9,
            'name': 'Finance approvals',
            'category': 'PURCHASE',
            'description': 'Finance review route.',
            'version': 2,
            'is_active': true,
            'lifecycle_status': 'PUBLISHED',
            'published_at': '2026-12-09T12:00:00Z',
            'steps': [
              {
                'step_order': 1,
                'parallel_group': 0,
                'quorum_required': 0,
                'role_required': 'APPROVER',
                'department_based': false,
                'sla_hours': 24,
                'is_final_step': true,
              },
            ],
          },
        ]),
        200,
      );
    });
    final repository = AdminRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
      profile: _profile,
    );

    await tester.pumpWidget(
      MaterialApp(home: WorkflowManagementPage(repository: repository)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Workflow versioning'), findsOneWidget);
    expect(find.text('Finance approvals'), findsOneWidget);
    expect(find.text('View versions'), findsOneWidget);

    await tester.tap(find.text('View versions'));
    await tester.pumpAndSettle();

    expect(find.text('Revision history'), findsOneWidget);
    expect(find.text('Published'), findsNWidgets(2));
    expect(find.text('Restore'), findsOneWidget);
  });
}

const _profile = UserProfile(
  id: 7,
  username: 'admin',
  email: 'admin@example.com',
  fullName: 'Admin User',
  role: 'ORG_ADMIN',
  phone: '',
  designation: '',
  organization: 'Example',
  department: null,
);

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
