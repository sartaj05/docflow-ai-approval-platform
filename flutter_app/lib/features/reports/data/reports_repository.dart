import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

import '../../../core/network/api_client.dart';
import 'report_models.dart';

enum ReportExport {
  requests('reports/requests.csv', 'approval_requests_report.csv'),
  analytics('reports/analytics.csv', 'approval_analytics.csv'),
  departments('reports/departments.csv', 'department_wise_report.csv'),
  risks('reports/risks.csv', 'risk_level_report.csv');

  const ReportExport(this.path, this.fileName);

  final String path;
  final String fileName;
}

class ReportsRepository {
  const ReportsRepository({required this.apiClient, required this.token});

  final ApiClient apiClient;
  final String token;

  Future<ReportDashboard> fetchSummary({
    Map<String, String> filters = const {},
  }) async {
    final response = await apiClient.fetchReportSummary(
      token: token,
      filters: filters,
    );
    return ReportDashboard.fromJson(response);
  }

  Future<http.Response> downloadCsv(
    ReportExport report, {
    Map<String, String> filters = const {},
  }) {
    return apiClient.downloadReportCsv(
      token: token,
      reportPath: report.path,
      filters: filters,
    );
  }

  Future<Uri?> saveCsv({
    required ReportExport report,
    Map<String, String> filters = const {},
  }) async {
    final response = await downloadCsv(report, filters: filters);
    return FilePicker.saveFile(
      fileName: report.fileName,
      bytes: response.bodyBytes,
      mimeType: 'text/csv',
    );
  }
}
