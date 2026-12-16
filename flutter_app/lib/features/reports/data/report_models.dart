class ReportDashboard {
  const ReportDashboard({
    required this.summary,
    required this.departments,
    required this.riskLevels,
    required this.turnaround,
    required this.sla,
    required this.riskTrends,
  });

  final ReportSummary summary;
  final List<DepartmentReport> departments;
  final List<RiskReport> riskLevels;
  final TurnaroundAnalytics turnaround;
  final SlaAnalytics sla;
  final RiskTrends riskTrends;

  factory ReportDashboard.fromJson(Map<String, dynamic> json) {
    final rawDepartments = json['departments'];
    final rawRiskLevels = json['risk_levels'];
    return ReportDashboard(
      summary: ReportSummary.fromJson(_asMap(json['summary'])),
      departments: rawDepartments is List
          ? rawDepartments
                .whereType<Map<String, dynamic>>()
                .map(DepartmentReport.fromJson)
                .toList(growable: false)
          : const <DepartmentReport>[],
      riskLevels: rawRiskLevels is List
          ? rawRiskLevels
                .whereType<Map<String, dynamic>>()
                .map(RiskReport.fromJson)
                .toList(growable: false)
          : const <RiskReport>[],
      turnaround: TurnaroundAnalytics.fromJson(_asMap(json['turnaround'])),
      sla: SlaAnalytics.fromJson(_asMap(json['sla'])),
      riskTrends: RiskTrends.fromJson(_asMap(json['risk_trends'])),
    );
  }
}

class ScheduledReport {
  const ScheduledReport({
    required this.id,
    required this.name,
    required this.reportType,
    required this.frequency,
    required this.recipientEmails,
    required this.filters,
    required this.nextRunAt,
    required this.lastRunAt,
    required this.lastStatus,
    required this.lastError,
    required this.isActive,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String name;
  final String reportType;
  final String frequency;
  final List<String> recipientEmails;
  final Map<String, dynamic> filters;
  final DateTime? nextRunAt;
  final DateTime? lastRunAt;
  final String lastStatus;
  final String lastError;
  final bool isActive;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory ScheduledReport.fromJson(Map<String, dynamic> json) {
    final rawRecipients = json['recipient_emails'];
    return ScheduledReport(
      id: _asInt(json['id']),
      name: _asString(json['name']),
      reportType: _asString(json['report_type']),
      frequency: _asString(json['frequency']),
      recipientEmails: rawRecipients is List
          ? rawRecipients.whereType<String>().toList(growable: false)
          : const <String>[],
      filters: _asMap(json['filters']),
      nextRunAt: _asDateTime(json['next_run_at']),
      lastRunAt: _asDateTime(json['last_run_at']),
      lastStatus: _asString(json['last_status']),
      lastError: _asString(json['last_error']),
      isActive: json['is_active'] == true,
      createdAt: _asDateTime(json['created_at']),
      updatedAt: _asDateTime(json['updated_at']),
    );
  }
}

class ScheduledReportExecution {
  const ScheduledReportExecution({
    required this.id,
    required this.scheduleId,
    required this.status,
    required this.filename,
    required this.fileSize,
    required this.recipientCount,
    required this.errorMessage,
    required this.startedAt,
    required this.completedAt,
  });

  final int id;
  final int scheduleId;
  final String status;
  final String filename;
  final int fileSize;
  final int recipientCount;
  final String errorMessage;
  final DateTime? startedAt;
  final DateTime? completedAt;

  factory ScheduledReportExecution.fromJson(Map<String, dynamic> json) {
    return ScheduledReportExecution(
      id: _asInt(json['id']),
      scheduleId: _asInt(json['schedule_id']),
      status: _asString(json['status']),
      filename: _asString(json['filename']),
      fileSize: _asInt(json['file_size']),
      recipientCount: _asInt(json['recipient_count']),
      errorMessage: _asString(json['error_message']),
      startedAt: _asDateTime(json['started_at']),
      completedAt: _asDateTime(json['completed_at']),
    );
  }
}

class ReportDownloadLog {
  const ReportDownloadLog({
    required this.id,
    required this.reportType,
    required this.filename,
    required this.fileSize,
    required this.userId,
    required this.downloadedAt,
  });

  final int id;
  final String reportType;
  final String filename;
  final int fileSize;
  final int? userId;
  final DateTime? downloadedAt;

  factory ReportDownloadLog.fromJson(Map<String, dynamic> json) {
    return ReportDownloadLog(
      id: _asInt(json['id']),
      reportType: _asString(json['report_type']),
      filename: _asString(json['filename']),
      fileSize: _asInt(json['file_size']),
      userId: _asNullableInt(json['user_id']),
      downloadedAt: _asDateTime(json['downloaded_at']),
    );
  }
}

class ReportSummary {
  const ReportSummary({
    required this.totalRequests,
    required this.draftCount,
    required this.submittedCount,
    required this.inReviewCount,
    required this.approvedCount,
    required this.rejectedCount,
    required this.cancelledCount,
    required this.highRiskCount,
    required this.mediumRiskCount,
    required this.lowRiskCount,
    required this.pendingRiskCount,
  });

  final int totalRequests;
  final int draftCount;
  final int submittedCount;
  final int inReviewCount;
  final int approvedCount;
  final int rejectedCount;
  final int cancelledCount;
  final int highRiskCount;
  final int mediumRiskCount;
  final int lowRiskCount;
  final int pendingRiskCount;

  factory ReportSummary.fromJson(Map<String, dynamic> json) {
    return ReportSummary(
      totalRequests: _asInt(json['total_requests']),
      draftCount: _asInt(json['draft_count']),
      submittedCount: _asInt(json['submitted_count']),
      inReviewCount: _asInt(json['in_review_count']),
      approvedCount: _asInt(json['approved_count']),
      rejectedCount: _asInt(json['rejected_count']),
      cancelledCount: _asInt(json['cancelled_count']),
      highRiskCount: _asInt(json['high_risk_count']),
      mediumRiskCount: _asInt(json['medium_risk_count']),
      lowRiskCount: _asInt(json['low_risk_count']),
      pendingRiskCount: _asInt(json['pending_risk_count']),
    );
  }
}

class DepartmentReport {
  const DepartmentReport({
    required this.id,
    required this.name,
    required this.total,
    required this.approved,
    required this.rejected,
    required this.inReview,
    required this.highRisk,
  });

  final int? id;
  final String name;
  final int total;
  final int approved;
  final int rejected;
  final int inReview;
  final int highRisk;

  factory DepartmentReport.fromJson(Map<String, dynamic> json) {
    return DepartmentReport(
      id: _asNullableInt(json['department__id']),
      name: _asString(json['department__name']).trim().isEmpty
          ? 'No Department'
          : _asString(json['department__name']),
      total: _asInt(json['total']),
      approved: _asInt(json['approved']),
      rejected: _asInt(json['rejected']),
      inReview: _asInt(json['in_review']),
      highRisk: _asInt(json['high_risk']),
    );
  }
}

class RiskReport {
  const RiskReport({required this.riskLevel, required this.total});

  final String riskLevel;
  final int total;

  factory RiskReport.fromJson(Map<String, dynamic> json) {
    return RiskReport(
      riskLevel: _asString(json['risk_level']).trim().isEmpty
          ? 'PENDING'
          : _asString(json['risk_level']),
      total: _asInt(json['total']),
    );
  }
}

class TurnaroundAnalytics {
  const TurnaroundAnalytics({
    required this.completedCount,
    required this.approvedCount,
    required this.rejectedCount,
    required this.averageHours,
    required this.medianHours,
  });

  final int completedCount;
  final int approvedCount;
  final int rejectedCount;
  final double averageHours;
  final double medianHours;

  factory TurnaroundAnalytics.fromJson(Map<String, dynamic> json) {
    return TurnaroundAnalytics(
      completedCount: _asInt(json['completed_count']),
      approvedCount: _asInt(json['approved_count']),
      rejectedCount: _asInt(json['rejected_count']),
      averageHours: _asDouble(json['average_hours']),
      medianHours: _asDouble(json['median_hours']),
    );
  }
}

class SlaAnalytics {
  const SlaAnalytics({
    required this.totalSteps,
    required this.breachedSteps,
    required this.pendingBreaches,
    required this.escalatedSteps,
    required this.breachRate,
    required this.departmentRows,
  });

  final int totalSteps;
  final int breachedSteps;
  final int pendingBreaches;
  final int escalatedSteps;
  final double breachRate;
  final List<SlaDepartmentRow> departmentRows;

  factory SlaAnalytics.fromJson(Map<String, dynamic> json) {
    final rawRows = json['department_rows'];
    return SlaAnalytics(
      totalSteps: _asInt(json['total_steps']),
      breachedSteps: _asInt(json['breached_steps']),
      pendingBreaches: _asInt(json['pending_breaches']),
      escalatedSteps: _asInt(json['escalated_steps']),
      breachRate: _asDouble(json['breach_rate']),
      departmentRows: rawRows is List
          ? rawRows
                .whereType<Map<String, dynamic>>()
                .map(SlaDepartmentRow.fromJson)
                .toList(growable: false)
          : const <SlaDepartmentRow>[],
    );
  }
}

class SlaDepartmentRow {
  const SlaDepartmentRow({
    required this.departmentName,
    required this.totalSteps,
    required this.breachedSteps,
    required this.pendingBreaches,
    required this.escalatedSteps,
  });

  final String departmentName;
  final int totalSteps;
  final int breachedSteps;
  final int pendingBreaches;
  final int escalatedSteps;

  factory SlaDepartmentRow.fromJson(Map<String, dynamic> json) {
    return SlaDepartmentRow(
      departmentName:
          _asString(json['request__department__name']).trim().isEmpty
          ? 'No Department'
          : _asString(json['request__department__name']),
      totalSteps: _asInt(json['total_steps']),
      breachedSteps: _asInt(json['breached_steps']),
      pendingBreaches: _asInt(json['pending_breaches']),
      escalatedSteps: _asInt(json['escalated_steps']),
    );
  }
}

class RiskTrends {
  const RiskTrends({
    required this.labels,
    required this.high,
    required this.medium,
    required this.low,
    required this.pending,
  });

  final List<String> labels;
  final List<int> high;
  final List<int> medium;
  final List<int> low;
  final List<int> pending;

  factory RiskTrends.fromJson(Map<String, dynamic> json) {
    return RiskTrends(
      labels: _asStrings(json['labels']),
      high: _asInts(json['high']),
      medium: _asInts(json['medium']),
      low: _asInts(json['low']),
      pending: _asInts(json['pending']),
    );
  }
}

Map<String, dynamic> _asMap(Object? value) {
  return value is Map<String, dynamic> ? value : const <String, dynamic>{};
}

String _asString(Object? value) => value is String ? value : '';

DateTime? _asDateTime(Object? value) {
  return value is String ? DateTime.tryParse(value) : null;
}

int _asInt(Object? value) => value is int ? value : int.tryParse('$value') ?? 0;

int? _asNullableInt(Object? value) {
  if (value == null) return null;
  return int.tryParse('$value');
}

double _asDouble(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse('$value') ?? 0;
}

List<String> _asStrings(Object? value) {
  return value is List
      ? value.whereType<String>().toList(growable: false)
      : const <String>[];
}

List<int> _asInts(Object? value) {
  return value is List
      ? value.map(_asInt).toList(growable: false)
      : const <int>[];
}
