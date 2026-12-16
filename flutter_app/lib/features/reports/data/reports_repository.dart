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

  Future<List<ScheduledReport>> fetchScheduledReports() async {
    final response = await apiClient.fetchScheduledReports(token);
    return response.map(ScheduledReport.fromJson).toList(growable: false);
  }

  Future<ScheduledReport> createScheduledReport({
    required String name,
    required String reportType,
    required String frequency,
    required List<String> recipientEmails,
    Map<String, dynamic> filters = const {},
  }) async {
    final response = await apiClient.createScheduledReport(
      token: token,
      payload: {
        'name': name.trim(),
        'report_type': reportType,
        'frequency': frequency,
        'recipient_emails': recipientEmails,
        'filters': filters,
      },
    );
    return ScheduledReport.fromJson(response);
  }

  Future<ScheduledReport> updateScheduledReport({
    required int scheduleId,
    String? name,
    String? reportType,
    String? frequency,
    List<String>? recipientEmails,
    Map<String, dynamic>? filters,
    bool? isActive,
  }) async {
    final payload = <String, dynamic>{
      if (name != null) 'name': name.trim(),
      if (reportType != null) 'report_type': reportType,
      if (frequency != null) 'frequency': frequency,
      if (recipientEmails != null) 'recipient_emails': recipientEmails,
      if (filters != null) 'filters': filters,
      if (isActive != null) 'is_active': isActive,
    };
    final response = await apiClient.updateScheduledReport(
      token: token,
      scheduleId: scheduleId,
      payload: payload,
    );
    return ScheduledReport.fromJson(response);
  }

  Future<void> deleteScheduledReport(int scheduleId) {
    return apiClient.deleteScheduledReport(token: token, scheduleId: scheduleId);
  }

  Future<List<ScheduledReportExecution>> fetchScheduledReportExecutions(
    int scheduleId,
  ) async {
    final response = await apiClient.fetchScheduledReportExecutions(
      token: token,
      scheduleId: scheduleId,
    );
    return response
        .map(ScheduledReportExecution.fromJson)
        .toList(growable: false);
  }

  Future<List<ReportDownloadLog>> fetchReportDownloadHistory() async {
    final response = await apiClient.fetchReportDownloadHistory(token);
    return response.map(ReportDownloadLog.fromJson).toList(growable: false);
  }
}
