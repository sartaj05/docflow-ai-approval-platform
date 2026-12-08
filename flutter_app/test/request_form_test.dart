import 'dart:async';
import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/requests/data/requests_repository.dart';
import 'package:docflow_flutter/features/requests/presentation/request_form_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  testWidgets('loads options and creates a draft request', (tester) async {
    var created = false;
    final repository = RequestsRepository(
      apiClient: ApiClient(
        client: _FakeHttpClient((request) {
          if (request.url.path.endsWith('/workflows/')) {
            return http.Response(
              jsonEncode([
                {
                  'id': 8,
                  'name': 'Purchase workflow',
                  'category': 'PURCHASE',
                  'description': '',
                  'version': 1,
                  'step_count': 2,
                },
              ]),
              200,
            );
          }
          if (request.url.path.endsWith('/departments/')) {
            return http.Response(
              jsonEncode([
                {
                  'id': 4,
                  'name': 'Design',
                  'description': '',
                  'head_name': null,
                },
              ]),
              200,
            );
          }

          created = true;
          expect(request.method, 'POST');
          expect(jsonDecode((request as http.Request).body), {
            'title': 'Laptop purchase',
            'category': 'GENERAL',
            'priority': 'MEDIUM',
            'description': 'For the design team.',
            'department': null,
            'workflow': null,
          });
          return http.Response(
            jsonEncode({
              'id': 42,
              'request_number': 'REQ-00042',
              'title': 'Laptop purchase',
              'category': 'PURCHASE',
              'priority': 'HIGH',
              'status': 'DRAFT',
              'risk_level': null,
              'department_name': 'Design',
              'created_by_name': 'Staff User',
              'workflow_name': 'Purchase workflow',
              'workflow_version': 1,
              'created_at': '2026-12-08T09:00:00Z',
              'submitted_at': null,
              'approved_at': null,
              'rejected_at': null,
              'description': 'For the design team.',
              'current_step': 0,
              'ai_summary': '',
              'ai_category': '',
              'ai_extracted_data': {},
              'risk_notes': '',
              'organization_id': 1,
              'department_id': 4,
              'workflow_id': 8,
              'workflow_snapshot': {},
              'created_by_id': 7,
              'updated_at': '2026-12-08T09:00:00Z',
            }),
            201,
          );
        }),
        baseUrl: 'http://localhost/api/v1',
      ),
      token: 'session-token',
    );

    await tester.pumpWidget(
      MaterialApp(home: _FormHost(repository: repository)),
    );
    await tester.tap(find.text('Open request form'));
    await tester.pumpAndSettle();

    expect(find.text('No workflow'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(0), 'Laptop purchase');
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'For the design team.',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -420));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create draft'));
    await tester.pumpAndSettle();

    expect(created, isTrue);
    expect(find.text('Open request form'), findsOneWidget);
  });
}

class _FormHost extends StatelessWidget {
  const _FormHost({required this.repository});

  final RequestsRepository repository;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ElevatedButton(
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => RequestFormPage(repository: repository),
            ),
          ),
          child: const Text('Open request form'),
        ),
      ),
    );
  }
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
