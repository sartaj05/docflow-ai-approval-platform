import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

import '../../../core/network/api_client.dart';
import 'audit_models.dart';

class AuditRepository {
  const AuditRepository({required this.apiClient, required this.token});

  final ApiClient apiClient;
  final String token;

  Future<AuditLogPage> fetchLogs({
    int page = 1,
    String? action,
    String? dateFrom,
    String? dateTo,
  }) async {
    final response = await apiClient.fetchAuditLogs(
      token: token,
      page: page,
      action: action,
      dateFrom: dateFrom,
      dateTo: dateTo,
    );
    return AuditLogPage.fromJson(response);
  }

  Future<AuditChainStatus> verifyChain() async {
    final response = await apiClient.verifyAuditChain(token);
    return AuditChainStatus.fromJson(response);
  }

  Future<http.Response> downloadCsv() {
    return apiClient.downloadAuditCsv(token);
  }

  Future<Uri?> saveCsv() async {
    final response = await downloadCsv();
    return FilePicker.saveFile(
      fileName: 'audit-logs.csv',
      bytes: response.bodyBytes,
      mimeType: 'text/csv',
    );
  }
}
