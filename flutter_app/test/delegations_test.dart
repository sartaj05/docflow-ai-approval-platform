import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/admin/data/admin_repository.dart';
import 'package:docflow_flutter/features/admin/presentation/delegations_page.dart';
import 'package:docflow_flutter/features/auth/data/auth_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('loads delegations and eligible candidates', () async {
    final client = _FakeHttpClient((request) {
      expect(request.method, 'GET');
      expect(request.headers['authorization'], 'Token session-token');
      if (request.url.path.endsWith('/delegations/')) {
        return http.Response(
          jsonEncode([
            {
              'id': 7,
              'delegator': {'id': 1, 'name': 'Asha Singh'},
              'delegate_to': {'id': 2, 'name': 'Ravi Shah'},
              'reason': 'Leave',
              'start_date': '2026-12-09',
              'end_date': '2026-12-15',
              'is_active': true,
              'is_currently_active': true,
            },
          ]),
          200,
        );
      }
      expect(request.url.path, '/api/v1/delegation-candidates/');
      return http.Response(
        jsonEncode([
          {
            'id': 1,
            'username': 'asha',
            'name': 'Asha Singh',
            'role': 'ORG_ADMIN',
            'department': 'Finance',
          },
          {
            'id': 2,
            'username': 'ravi',
            'name': 'Ravi Shah',
            'role': 'APPROVER',
            'department': 'Finance',
          },
        ]),
        200,
      );
    });
    final repository = AdminRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
      profile: const UserProfile(
        id: 1,
        username: 'asha',
        email: 'asha@example.com',
        fullName: 'Asha Singh',
        organization: 'Acme',
        department: 'Finance',
        role: 'ORG_ADMIN',
        phone: '',
        designation: '',
      ),
    );

    final delegations = await repository.fetchDelegations();
    final candidates = await repository.fetchDelegationCandidates();

    expect(delegations.single.delegateTo.name, 'Ravi Shah');
    expect(candidates.length, 2);
  });

  test('posts create and deactivate delegation contracts', () async {
    final calls = <String>[];
    final client = _FakeHttpClient((request) {
      calls.add('${request.method} ${request.url.path}');
      expect(request.headers['authorization'], 'Token session-token');
      expect(request.headers['content-type'], 'application/json');
      final body = jsonDecode((request as http.Request).body);
      if (request.url.path.endsWith('/create/')) {
        expect(body, {
          'delegator_id': 1,
          'delegate_to_id': 2,
          'start_date': '2026-12-09',
          'end_date': '2026-12-15',
          'reason': 'Leave',
        });
      } else {
        expect(request.url.path, '/api/v1/delegations/7/deactivate/');
        expect(body, isEmpty);
      }
      return http.Response(
        jsonEncode({
          'id': 7,
          'delegator': {'id': 1, 'name': 'Asha Singh'},
          'delegate_to': {'id': 2, 'name': 'Ravi Shah'},
          'reason': 'Leave',
          'start_date': '2026-12-09',
          'end_date': '2026-12-15',
          'is_active': false,
          'is_currently_active': false,
        }),
        200,
      );
    });
    final repository = AdminRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
      profile: const UserProfile(
        id: 1,
        username: 'asha',
        email: 'asha@example.com',
        fullName: 'Asha Singh',
        organization: 'Acme',
        department: 'Finance',
        role: 'ORG_ADMIN',
        phone: '',
        designation: '',
      ),
    );

    await repository.createDelegation(
      delegatorId: 1,
      delegateToId: 2,
      startDate: DateTime(2026, 12, 9),
      endDate: DateTime(2026, 12, 15),
      reason: 'Leave',
    );
    final result = await repository.deactivateDelegation(7);

    expect(result.isActive, false);
    expect(calls, [
      'POST /api/v1/delegations/create/',
      'POST /api/v1/delegations/7/deactivate/',
    ]);
  });

  testWidgets('renders delegation form and active history', (tester) async {
    final client = _FakeHttpClient((request) {
      if (request.url.path.endsWith('/delegations/')) {
        return http.Response(
          jsonEncode([
            {
              'id': 7,
              'delegator': {'id': 1, 'name': 'Asha Singh'},
              'delegate_to': {'id': 2, 'name': 'Ravi Shah'},
              'reason': 'Leave',
              'start_date': '2026-12-09',
              'end_date': '2026-12-15',
              'is_active': true,
              'is_currently_active': true,
            },
          ]),
          200,
        );
      }
      return http.Response(
        jsonEncode([
          {
            'id': 1,
            'username': 'asha',
            'name': 'Asha Singh',
            'role': 'ORG_ADMIN',
            'department': 'Finance',
          },
          {
            'id': 2,
            'username': 'ravi',
            'name': 'Ravi Shah',
            'role': 'APPROVER',
            'department': 'Finance',
          },
        ]),
        200,
      );
    });
    final repository = AdminRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
      profile: const UserProfile(
        id: 1,
        username: 'asha',
        email: 'asha@example.com',
        fullName: 'Asha Singh',
        organization: 'Acme',
        department: 'Finance',
        role: 'ORG_ADMIN',
        phone: '',
        designation: '',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(home: DelegationsPage(repository: repository)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Create delegation'), findsNWidgets(2));
    expect(find.text('Delegation history'), findsOneWidget);
    expect(find.text('Asha Singh → Ravi Shah'), findsOneWidget);
    expect(find.text('Active now'), findsOneWidget);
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
