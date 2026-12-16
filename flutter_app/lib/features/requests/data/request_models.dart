class RequestPage {
  const RequestPage({
    required this.count,
    required this.next,
    required this.previous,
    required this.results,
  });

  final int count;
  final String? next;
  final String? previous;
  final List<ApprovalRequestSummary> results;

  bool get hasNext => next != null;

  int get nextPage => _pageFromUrl(next) ?? 2;

  RequestPage append(RequestPage page) {
    return RequestPage(
      count: page.count,
      next: page.next,
      previous: previous,
      results: [...results, ...page.results],
    );
  }

  factory RequestPage.fromJson(Map<String, dynamic> json) {
    final rawResults = json['results'];
    return RequestPage(
      count: _asInt(json['count']),
      next: _asNullableString(json['next']),
      previous: _asNullableString(json['previous']),
      results: rawResults is List
          ? rawResults
                .whereType<Map<String, dynamic>>()
                .map(ApprovalRequestSummary.fromJson)
                .toList(growable: false)
          : const [],
    );
  }
}

class ApprovalRequestSummary {
  const ApprovalRequestSummary({
    required this.id,
    required this.requestNumber,
    required this.title,
    required this.category,
    required this.priority,
    required this.status,
    required this.riskLevel,
    required this.departmentName,
    required this.createdByName,
    required this.workflowName,
    required this.workflowVersion,
    required this.createdAt,
    required this.submittedAt,
    required this.approvedAt,
    required this.rejectedAt,
  });

  final int id;
  final String requestNumber;
  final String title;
  final String category;
  final String priority;
  final String status;
  final String? riskLevel;
  final String? departmentName;
  final String? createdByName;
  final String? workflowName;
  final int workflowVersion;
  final DateTime? createdAt;
  final DateTime? submittedAt;
  final DateTime? approvedAt;
  final DateTime? rejectedAt;

  factory ApprovalRequestSummary.fromJson(Map<String, dynamic> json) {
    return ApprovalRequestSummary(
      id: _asInt(json['id']),
      requestNumber: _asString(json['request_number']),
      title: _asString(json['title']),
      category: _asString(json['category']),
      priority: _asString(json['priority']),
      status: _asString(json['status']),
      riskLevel: _asNullableString(json['risk_level']),
      departmentName: _asNullableString(json['department_name']),
      createdByName: _asNullableString(json['created_by_name']),
      workflowName: _asNullableString(json['workflow_name']),
      workflowVersion: _asInt(json['workflow_version']),
      createdAt: _asDateTime(json['created_at']),
      submittedAt: _asDateTime(json['submitted_at']),
      approvedAt: _asDateTime(json['approved_at']),
      rejectedAt: _asDateTime(json['rejected_at']),
    );
  }
}

class ApprovalRequestDetail extends ApprovalRequestSummary {
  const ApprovalRequestDetail({
    required super.id,
    required super.requestNumber,
    required super.title,
    required super.category,
    required super.priority,
    required super.status,
    required super.riskLevel,
    required super.departmentName,
    required super.createdByName,
    required super.workflowName,
    required super.workflowVersion,
    required super.createdAt,
    required super.submittedAt,
    required super.approvedAt,
    required super.rejectedAt,
    required this.description,
    required this.currentStep,
    required this.aiSummary,
    required this.aiCategory,
    required this.aiExtractedData,
    required this.riskNotes,
    required this.organizationId,
    required this.departmentId,
    required this.workflowId,
    required this.workflowSnapshot,
    required this.createdById,
    required this.updatedAt,
  });

  final String description;
  final int currentStep;
  final String aiSummary;
  final String aiCategory;
  final Map<String, dynamic> aiExtractedData;
  final String riskNotes;
  final int? organizationId;
  final int? departmentId;
  final int? workflowId;
  final Map<String, dynamic> workflowSnapshot;
  final int? createdById;
  final DateTime? updatedAt;

  factory ApprovalRequestDetail.fromJson(Map<String, dynamic> json) {
    final summary = ApprovalRequestSummary.fromJson(json);
    return ApprovalRequestDetail(
      id: summary.id,
      requestNumber: summary.requestNumber,
      title: summary.title,
      category: summary.category,
      priority: summary.priority,
      status: summary.status,
      riskLevel: summary.riskLevel,
      departmentName: summary.departmentName,
      createdByName: summary.createdByName,
      workflowName: summary.workflowName,
      workflowVersion: summary.workflowVersion,
      createdAt: summary.createdAt,
      submittedAt: summary.submittedAt,
      approvedAt: summary.approvedAt,
      rejectedAt: summary.rejectedAt,
      description: _asString(json['description']),
      currentStep: _asInt(json['current_step']),
      aiSummary: _asString(json['ai_summary']),
      aiCategory: _asString(json['ai_category']),
      aiExtractedData: _asMap(json['ai_extracted_data']),
      riskNotes: _asString(json['risk_notes']),
      organizationId: _asNullableInt(json['organization_id']),
      departmentId: _asNullableInt(json['department_id']),
      workflowId: _asNullableInt(json['workflow_id']),
      workflowSnapshot: _asMap(json['workflow_snapshot']),
      createdById: _asNullableInt(json['created_by_id']),
      updatedAt: _asDateTime(json['updated_at']),
    );
  }
}

class OfflineRequestDraft {
  const OfflineRequestDraft({
    required this.id,
    required this.title,
    required this.category,
    required this.priority,
    required this.description,
    required this.departmentId,
    required this.workflowId,
    required this.savedAt,
  });

  final String id;
  final String title;
  final String category;
  final String priority;
  final String description;
  final int? departmentId;
  final int? workflowId;
  final DateTime savedAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'category': category,
    'priority': priority,
    'description': description,
    'department_id': departmentId,
    'workflow_id': workflowId,
    'saved_at': savedAt.toUtc().toIso8601String(),
  };

  factory OfflineRequestDraft.fromJson(Map<String, dynamic> json) {
    return OfflineRequestDraft(
      id: _asString(json['id']),
      title: _asString(json['title']),
      category: _asString(json['category']),
      priority: _asString(json['priority']),
      description: _asString(json['description']),
      departmentId: _asNullableInt(json['department_id']),
      workflowId: _asNullableInt(json['workflow_id']),
      savedAt: _asDateTime(json['saved_at']) ?? DateTime.now(),
    );
  }
}

class ApprovalCertificate {
  const ApprovalCertificate({
    required this.id,
    required this.requestId,
    required this.requestNumber,
    required this.verificationCode,
    required this.certificateHash,
    required this.verificationUrl,
    required this.signedBy,
    required this.signedByRole,
    required this.organizationName,
    required this.signedAt,
    required this.isValid,
  });

  final int id;
  final int requestId;
  final String requestNumber;
  final String verificationCode;
  final String certificateHash;
  final String verificationUrl;
  final String signedBy;
  final String signedByRole;
  final String organizationName;
  final DateTime? signedAt;
  final bool isValid;

  factory ApprovalCertificate.fromJson(Map<String, dynamic> json) {
    return ApprovalCertificate(
      id: _asInt(json['id']),
      requestId: _asInt(json['request_id']),
      requestNumber: _asString(json['request_number']),
      verificationCode: _asString(json['verification_code']),
      certificateHash: _asString(json['certificate_hash']),
      verificationUrl: _asString(json['verification_url']),
      signedBy: _asString(json['signed_by']),
      signedByRole: _asString(json['signed_by_role']),
      organizationName: _asString(json['organization_name']),
      signedAt: _asDateTime(json['signed_at']),
      isValid: json['is_valid'] == true,
    );
  }
}

class ElectronicSignature {
  const ElectronicSignature({
    required this.id,
    required this.requestId,
    required this.signerId,
    required this.signer,
    required this.status,
    required this.consentText,
    required this.declineReason,
    required this.signatureHash,
    required this.requestedAt,
    required this.signedAt,
    required this.expiresAt,
  });

  final int? id;
  final int? requestId;
  final int? signerId;
  final String? signer;
  final String status;
  final String consentText;
  final String declineReason;
  final String signatureHash;
  final DateTime? requestedAt;
  final DateTime? signedAt;
  final DateTime? expiresAt;

  factory ElectronicSignature.fromJson(Map<String, dynamic> json) {
    return ElectronicSignature(
      id: _asNullableInt(json['id']),
      requestId: _asNullableInt(json['request_id']),
      signerId: _asNullableInt(json['signer_id']),
      signer: _asNullableString(json['signer']),
      status: _asString(json['status']),
      consentText: _asString(json['consent_text']),
      declineReason: _asString(json['decline_reason']),
      signatureHash: _asString(json['signature_hash']),
      requestedAt: _asDateTime(json['requested_at']),
      signedAt: _asDateTime(json['signed_at']),
      expiresAt: _asDateTime(json['expires_at']),
    );
  }
}

class ExternalSignatureEnvelope {
  const ExternalSignatureEnvelope({
    required this.id,
    required this.provider,
    required this.externalId,
    required this.status,
    required this.signingUrl,
    required this.lastSyncedAt,
  });

  final int id;
  final String provider;
  final String externalId;
  final String status;
  final String signingUrl;
  final DateTime? lastSyncedAt;

  factory ExternalSignatureEnvelope.fromJson(Map<String, dynamic> json) {
    return ExternalSignatureEnvelope(
      id: _asInt(json['id']),
      provider: _asString(json['provider']),
      externalId: _asString(json['external_id']),
      status: _asString(json['status']),
      signingUrl: _asString(json['signing_url']),
      lastSyncedAt: _asDateTime(json['last_synced_at']),
    );
  }
}

class WorkflowOption {
  const WorkflowOption({
    required this.id,
    required this.name,
    required this.category,
    required this.description,
    required this.version,
    required this.stepCount,
  });

  final int id;
  final String name;
  final String category;
  final String description;
  final int version;
  final int stepCount;

  factory WorkflowOption.fromJson(Map<String, dynamic> json) {
    return WorkflowOption(
      id: _asInt(json['id']),
      name: _asString(json['name']),
      category: _asString(json['category']),
      description: _asString(json['description']),
      version: _asInt(json['version']),
      stepCount: _asInt(json['step_count']),
    );
  }
}

class DepartmentOption {
  const DepartmentOption({
    required this.id,
    required this.name,
    required this.description,
    required this.headName,
  });

  final int id;
  final String name;
  final String description;
  final String? headName;

  factory DepartmentOption.fromJson(Map<String, dynamic> json) {
    return DepartmentOption(
      id: _asInt(json['id']),
      name: _asString(json['name']),
      description: _asString(json['description']),
      headName: _asNullableString(json['head_name']),
    );
  }
}

class RequestFormOptions {
  const RequestFormOptions({
    required this.workflows,
    required this.departments,
  });

  final List<WorkflowOption> workflows;
  final List<DepartmentOption> departments;
}

class RequestShareLink {
  const RequestShareLink({
    required this.id,
    required this.title,
    required this.summaryUrl,
    required this.archiveUrl,
    required this.allowSummaryView,
    required this.allowArchiveDownload,
    required this.expiresAt,
    required this.isActive,
    required this.isExpired,
    required this.isValid,
    required this.accessCount,
    required this.lastAccessedAt,
    required this.createdAt,
  });

  final int id;
  final String title;
  final String summaryUrl;
  final String? archiveUrl;
  final bool allowSummaryView;
  final bool allowArchiveDownload;
  final DateTime? expiresAt;
  final bool isActive;
  final bool isExpired;
  final bool isValid;
  final int accessCount;
  final DateTime? lastAccessedAt;
  final DateTime? createdAt;

  factory RequestShareLink.fromJson(Map<String, dynamic> json) {
    return RequestShareLink(
      id: _asInt(json['id']),
      title: _asString(json['title']),
      summaryUrl: _asString(json['summary_url']),
      archiveUrl: _asNullableString(json['archive_url']),
      allowSummaryView: json['allow_summary_view'] == true,
      allowArchiveDownload: json['allow_archive_download'] == true,
      expiresAt: _asDateTime(json['expires_at']),
      isActive: json['is_active'] == true,
      isExpired: json['is_expired'] == true,
      isValid: json['is_valid'] == true,
      accessCount: _asInt(json['access_count']),
      lastAccessedAt: _asDateTime(json['last_accessed_at']),
      createdAt: _asDateTime(json['created_at']),
    );
  }
}

int _asInt(Object? value) => value is int ? value : int.tryParse('$value') ?? 0;

int? _asNullableInt(Object? value) {
  if (value == null) return null;
  return int.tryParse('$value');
}

String _asString(Object? value) => value is String ? value : '';

String? _asNullableString(Object? value) {
  return value is String && value.trim().isNotEmpty ? value : null;
}

DateTime? _asDateTime(Object? value) {
  return value is String ? DateTime.tryParse(value) : null;
}

Map<String, dynamic> _asMap(Object? value) {
  return value is Map<String, dynamic> ? value : const {};
}

int? _pageFromUrl(String? value) {
  if (value == null) return null;
  return int.tryParse(Uri.parse(value).queryParameters['page'] ?? '');
}
