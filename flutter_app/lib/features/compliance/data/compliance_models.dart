class ComplianceWorkspace {
  const ComplianceWorkspace({
    required this.summary,
    required this.legalHolds,
    required this.dsarExports,
  });

  final ComplianceSummary summary;
  final List<LegalHold> legalHolds;
  final List<DataSubjectExport> dsarExports;
}

class ComplianceSummary {
  const ComplianceSummary({
    required this.activeLegalHolds,
    required this.heldRequests,
    required this.pendingDsarExports,
    required this.completedDsarExports,
    required this.failedDsarExports,
    required this.privacyFindings,
    required this.pendingVirusScans,
    required this.requestsByStatus,
  });

  final int activeLegalHolds;
  final int heldRequests;
  final int pendingDsarExports;
  final int completedDsarExports;
  final int failedDsarExports;
  final int privacyFindings;
  final int pendingVirusScans;
  final List<ComplianceStatusCount> requestsByStatus;

  factory ComplianceSummary.fromJson(Map<String, dynamic> json) {
    final dsar = _asMap(json['dsar_exports']);
    final rawStatuses = json['requests_by_status'];
    return ComplianceSummary(
      activeLegalHolds: _asInt(json['active_legal_holds']),
      heldRequests: _asInt(json['held_requests']),
      pendingDsarExports: _asInt(dsar['pending']),
      completedDsarExports: _asInt(dsar['completed']),
      failedDsarExports: _asInt(dsar['failed']),
      privacyFindings: _asInt(json['privacy_findings']),
      pendingVirusScans: _asInt(json['pending_virus_scans']),
      requestsByStatus: rawStatuses is List
          ? rawStatuses
                .whereType<Map<String, dynamic>>()
                .map(ComplianceStatusCount.fromJson)
                .toList(growable: false)
          : const <ComplianceStatusCount>[],
    );
  }
}

class ComplianceStatusCount {
  const ComplianceStatusCount({required this.status, required this.total});

  final String status;
  final int total;

  factory ComplianceStatusCount.fromJson(Map<String, dynamic> json) {
    return ComplianceStatusCount(
      status: _asString(json['status']),
      total: _asInt(json['total']),
    );
  }
}

class LegalHold {
  const LegalHold({
    required this.id,
    required this.name,
    required this.reason,
    required this.scope,
    required this.documentRequestId,
    required this.isActive,
    required this.createdAt,
    required this.releasedAt,
  });

  final int id;
  final String name;
  final String reason;
  final String scope;
  final int? documentRequestId;
  final bool isActive;
  final DateTime? createdAt;
  final DateTime? releasedAt;

  factory LegalHold.fromJson(Map<String, dynamic> json) {
    return LegalHold(
      id: _asInt(json['id']),
      name: _asString(json['name']),
      reason: _asString(json['reason']),
      scope: _asString(json['scope']),
      documentRequestId: _asNullableInt(json['document_request_id']),
      isActive: json['is_active'] == true,
      createdAt: _asDateTime(json['created_at']),
      releasedAt: _asDateTime(json['released_at']),
    );
  }
}

class DataSubjectExport {
  const DataSubjectExport({
    required this.id,
    required this.subjectUserId,
    required this.subjectEmail,
    required this.status,
    required this.exportData,
    required this.errorMessage,
    required this.completedAt,
    required this.createdAt,
  });

  final int id;
  final int? subjectUserId;
  final String subjectEmail;
  final String status;
  final Map<String, dynamic> exportData;
  final String errorMessage;
  final DateTime? completedAt;
  final DateTime? createdAt;

  factory DataSubjectExport.fromJson(Map<String, dynamic> json) {
    return DataSubjectExport(
      id: _asInt(json['id']),
      subjectUserId: _asNullableInt(json['subject_user_id']),
      subjectEmail: _asString(json['subject_email']),
      status: _asString(json['status']),
      exportData: _asMap(json['export_data']),
      errorMessage: _asString(json['error_message']),
      completedAt: _asDateTime(json['completed_at']),
      createdAt: _asDateTime(json['created_at']),
    );
  }
}

Map<String, dynamic> _asMap(Object? value) {
  return value is Map<String, dynamic> ? value : const <String, dynamic>{};
}

int _asInt(Object? value) => value is int ? value : int.tryParse('$value') ?? 0;

int? _asNullableInt(Object? value) {
  if (value == null) return null;
  return int.tryParse('$value');
}

String _asString(Object? value) => value is String ? value : '';

DateTime? _asDateTime(Object? value) {
  return value is String ? DateTime.tryParse(value) : null;
}
