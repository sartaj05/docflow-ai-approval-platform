class DocumentAttachment {
  const DocumentAttachment({
    required this.id,
    required this.bundleId,
    required this.originalFilename,
    required this.fileType,
    required this.fileSize,
    required this.aiProcessed,
    required this.aiConfidence,
    required this.aiReviewStatus,
    required this.aiSummary,
    required this.aiCategory,
    required this.riskLevel,
    required this.riskNotes,
    required this.ocrUsed,
    required this.ocrLanguage,
    required this.ocrConfidence,
    required this.ocrStatus,
    required this.translationLanguage,
    required this.translationStatus,
    required this.translationError,
    required this.processingError,
    required this.processingStatus,
    required this.processingAttempts,
    required this.virusScanStatus,
    required this.virusScanMessage,
    required this.createdAt,
    required this.downloadUrl,
  });

  final int id;
  final int? bundleId;
  final String originalFilename;
  final String fileType;
  final int fileSize;
  final bool aiProcessed;
  final double? aiConfidence;
  final String aiReviewStatus;
  final String aiSummary;
  final String aiCategory;
  final String? riskLevel;
  final String riskNotes;
  final bool ocrUsed;
  final String ocrLanguage;
  final double? ocrConfidence;
  final String ocrStatus;
  final String translationLanguage;
  final String translationStatus;
  final String translationError;
  final String processingError;
  final String processingStatus;
  final int processingAttempts;
  final String virusScanStatus;
  final String virusScanMessage;
  final DateTime? createdAt;
  final String? downloadUrl;

  factory DocumentAttachment.fromJson(Map<String, dynamic> json) {
    return DocumentAttachment(
      id: _asInt(json['id']),
      bundleId: _asNullableInt(json['bundle_id']),
      originalFilename: _asString(json['original_filename']),
      fileType: _asString(json['file_type']),
      fileSize: _asInt(json['file_size']),
      aiProcessed: json['ai_processed'] == true,
      aiConfidence: _asNullableDouble(json['ai_confidence']),
      aiReviewStatus: _asString(json['ai_review_status']),
      aiSummary: _asString(json['ai_summary']),
      aiCategory: _asString(json['ai_category']),
      riskLevel: _asNullableString(json['risk_level']),
      riskNotes: _asString(json['risk_notes']),
      ocrUsed: json['ocr_used'] == true,
      ocrLanguage: _asString(json['ocr_language']),
      ocrConfidence: _asNullableDouble(json['ocr_confidence']),
      ocrStatus: _asString(json['ocr_status']),
      translationLanguage: _asString(json['translation_language']),
      translationStatus: _asString(json['translation_status']),
      translationError: _asString(json['translation_error']),
      processingError: _asString(json['processing_error']),
      processingStatus: _asString(json['processing_status']),
      processingAttempts: _asInt(json['processing_attempts']),
      virusScanStatus: _asString(json['virus_scan_status']),
      virusScanMessage: _asString(json['virus_scan_message']),
      createdAt: _asDateTime(json['created_at']),
      downloadUrl: _asNullableString(json['download_url']),
    );
  }
}

class DocumentVersion {
  const DocumentVersion({
    required this.id,
    required this.versionNumber,
    required this.filename,
    required this.fileType,
    required this.fileSize,
    required this.extractedTextLength,
    required this.riskLevel,
    required this.aiProcessed,
    required this.changeNote,
    required this.changedBy,
    required this.createdAt,
  });

  final int id;
  final int versionNumber;
  final String filename;
  final String fileType;
  final int fileSize;
  final int extractedTextLength;
  final String? riskLevel;
  final bool aiProcessed;
  final String changeNote;
  final String? changedBy;
  final DateTime? createdAt;

  factory DocumentVersion.fromJson(Map<String, dynamic> json) {
    return DocumentVersion(
      id: _asInt(json['id']),
      versionNumber: _asInt(json['version_number']),
      filename: _asString(json['filename']),
      fileType: _asString(json['file_type']),
      fileSize: _asInt(json['file_size']),
      extractedTextLength: _asInt(json['extracted_text_length']),
      riskLevel: _asNullableString(json['risk_level']),
      aiProcessed: json['ai_processed'] == true,
      changeNote: _asString(json['change_note']),
      changedBy: _asNullableString(json['changed_by']),
      createdAt: _asDateTime(json['created_at']),
    );
  }
}

class DocumentVersionHistory {
  const DocumentVersionHistory({
    required this.attachmentId,
    required this.currentVersionNumber,
    required this.versions,
  });

  final int attachmentId;
  final int currentVersionNumber;
  final List<DocumentVersion> versions;

  factory DocumentVersionHistory.fromJson(Map<String, dynamic> json) {
    final current = json['current'];
    final rawVersions = json['versions'];
    return DocumentVersionHistory(
      attachmentId: _asInt(json['attachment_id']),
      currentVersionNumber: current is Map<String, dynamic>
          ? _asInt(current['version_number'])
          : 0,
      versions: rawVersions is List
          ? rawVersions
                .whereType<Map<String, dynamic>>()
                .map(DocumentVersion.fromJson)
                .toList(growable: false)
          : const <DocumentVersion>[],
    );
  }
}

class AIProcessingRun {
  const AIProcessingRun({
    required this.id,
    required this.versionId,
    required this.success,
    required this.sourceTextType,
    required this.sourceTextLength,
    required this.aiSummary,
    required this.aiCategory,
    required this.riskLevel,
    required this.processingTimeMs,
    required this.processedBy,
    required this.createdAt,
    required this.aiExtractedData,
    required this.riskNotes,
  });

  final int id;
  final int? versionId;
  final bool success;
  final String sourceTextType;
  final int sourceTextLength;
  final String aiSummary;
  final String aiCategory;
  final String? riskLevel;
  final int processingTimeMs;
  final String? processedBy;
  final DateTime? createdAt;
  final Map<String, dynamic> aiExtractedData;
  final String riskNotes;

  factory AIProcessingRun.fromJson(Map<String, dynamic> json) {
    return AIProcessingRun(
      id: _asInt(json['id']),
      versionId: _asNullableInt(json['version_id']),
      success: json['success'] == true,
      sourceTextType: _asString(json['source_text_type']),
      sourceTextLength: _asInt(json['source_text_length']),
      aiSummary: _asString(json['ai_summary']),
      aiCategory: _asString(json['ai_category']),
      riskLevel: _asNullableString(json['risk_level']),
      processingTimeMs: _asInt(json['processing_time_ms']),
      processedBy: _asNullableString(json['processed_by']),
      createdAt: _asDateTime(json['created_at']),
      aiExtractedData: json['ai_extracted_data'] is Map<String, dynamic>
          ? json['ai_extracted_data'] as Map<String, dynamic>
          : const <String, dynamic>{},
      riskNotes: _asString(json['risk_notes']),
    );
  }
}

class AIProcessingHistoryPage {
  const AIProcessingHistoryPage({required this.count, required this.results});

  final int count;
  final List<AIProcessingRun> results;

  factory AIProcessingHistoryPage.fromJson(Map<String, dynamic> json) {
    final rawResults = json['results'];
    return AIProcessingHistoryPage(
      count: _asInt(json['count']),
      results: rawResults is List
          ? rawResults
                .whereType<Map<String, dynamic>>()
                .map(AIProcessingRun.fromJson)
                .toList(growable: false)
          : const <AIProcessingRun>[],
    );
  }
}

class DocumentMetadata {
  const DocumentMetadata({
    required this.attachmentId,
    required this.documentType,
    required this.confidence,
    required this.fields,
    required this.source,
    required this.needsReview,
    required this.extractedAt,
  });

  final int attachmentId;
  final String documentType;
  final double confidence;
  final Map<String, dynamic> fields;
  final String source;
  final bool needsReview;
  final DateTime? extractedAt;

  factory DocumentMetadata.fromJson(Map<String, dynamic> json) {
    return DocumentMetadata(
      attachmentId: _asInt(json['attachment_id']),
      documentType: _asString(json['document_type']),
      confidence: _asNullableDouble(json['confidence']) ?? 0,
      fields: _asMap(json['fields']),
      source: _asString(json['source']),
      needsReview: json['needs_review'] == true,
      extractedAt: _asDateTime(json['extracted_at']),
    );
  }
}

class DocumentPrivacyScan {
  const DocumentPrivacyScan({
    required this.attachmentId,
    required this.findingCount,
    required this.piiTypes,
    required this.findings,
    required this.redactedText,
    required this.scannedAt,
  });

  final int attachmentId;
  final int findingCount;
  final List<String> piiTypes;
  final List<String> findings;
  final String redactedText;
  final DateTime? scannedAt;

  factory DocumentPrivacyScan.fromJson(Map<String, dynamic> json) {
    return DocumentPrivacyScan(
      attachmentId: _asInt(json['attachment_id']),
      findingCount: _asInt(json['finding_count']),
      piiTypes: _asStrings(json['pii_types']),
      findings: _asStrings(json['findings']),
      redactedText: _asString(json['redacted_text']),
      scannedAt: _asDateTime(json['scanned_at']),
    );
  }
}

class DocumentVersionComparison {
  const DocumentVersionComparison({
    required this.versionId,
    required this.versionNumber,
    required this.currentFilename,
    required this.previousTextLength,
    required this.currentTextLength,
    required this.diff,
    required this.diffTruncated,
  });

  final int versionId;
  final int versionNumber;
  final String currentFilename;
  final int previousTextLength;
  final int currentTextLength;
  final List<String> diff;
  final bool diffTruncated;

  factory DocumentVersionComparison.fromJson(Map<String, dynamic> json) {
    return DocumentVersionComparison(
      versionId: _asInt(json['version_id']),
      versionNumber: _asInt(json['version_number']),
      currentFilename: _asString(json['current_filename']),
      previousTextLength: _asInt(json['previous_text_length']),
      currentTextLength: _asInt(json['current_text_length']),
      diff: _asStrings(json['diff']),
      diffTruncated: json['diff_truncated'] == true,
    );
  }
}

class RequestRiskAssessment {
  const RequestRiskAssessment({
    required this.requestId,
    required this.score,
    required this.level,
    required this.factors,
    required this.rationale,
    required this.recommendedAction,
    required this.modelVersion,
    required this.assessedAt,
  });

  final int requestId;
  final double score;
  final String level;
  final List<String> factors;
  final String rationale;
  final String recommendedAction;
  final String modelVersion;
  final DateTime? assessedAt;

  factory RequestRiskAssessment.fromJson(Map<String, dynamic> json) {
    return RequestRiskAssessment(
      requestId: _asInt(json['request_id']),
      score: _asNullableDouble(json['score']) ?? 0,
      level: _asString(json['level']),
      factors: _asStrings(json['factors']),
      rationale: _asString(json['rationale']),
      recommendedAction: _asString(json['recommended_action']),
      modelVersion: _asString(json['model_version']),
      assessedAt: _asDateTime(json['assessed_at']),
    );
  }
}

class AIReviewQueueItem {
  const AIReviewQueueItem({
    required this.id,
    required this.requestId,
    required this.requestNumber,
    required this.filename,
    required this.aiConfidence,
    required this.aiReviewStatus,
    required this.aiSummary,
    required this.aiCategory,
    required this.aiExtractedData,
    required this.riskLevel,
    required this.riskNotes,
    required this.createdAt,
  });

  final int id;
  final int requestId;
  final String requestNumber;
  final String filename;
  final double? aiConfidence;
  final String aiReviewStatus;
  final String aiSummary;
  final String aiCategory;
  final Map<String, dynamic> aiExtractedData;
  final String? riskLevel;
  final String riskNotes;
  final DateTime? createdAt;

  factory AIReviewQueueItem.fromJson(Map<String, dynamic> json) {
    return AIReviewQueueItem(
      id: _asInt(json['id']),
      requestId: _asInt(json['request_id']),
      requestNumber: _asString(json['request_number']),
      filename: _asString(json['filename']),
      aiConfidence: _asNullableDouble(json['ai_confidence']),
      aiReviewStatus: _asString(json['ai_review_status']),
      aiSummary: _asString(json['ai_summary']),
      aiCategory: _asString(json['ai_category']),
      aiExtractedData: json['ai_extracted_data'] is Map<String, dynamic>
          ? json['ai_extracted_data'] as Map<String, dynamic>
          : const <String, dynamic>{},
      riskLevel: _asNullableString(json['risk_level']),
      riskNotes: _asString(json['risk_notes']),
      createdAt: _asDateTime(json['created_at']),
    );
  }
}

int _asInt(Object? value) => value is int ? value : int.tryParse('$value') ?? 0;

int? _asNullableInt(Object? value) {
  if (value == null) return null;
  return int.tryParse('$value');
}

double? _asNullableDouble(Object? value) {
  if (value == null) return null;
  return double.tryParse('$value');
}

String _asString(Object? value) => value is String ? value : '';

Map<String, dynamic> _asMap(Object? value) {
  return value is Map<String, dynamic>
      ? value
      : const <String, dynamic>{};
}

List<String> _asStrings(Object? value) {
  return value is List
      ? value.whereType<String>().toList(growable: false)
      : const <String>[];
}

String? _asNullableString(Object? value) {
  return value is String && value.trim().isNotEmpty ? value : null;
}

DateTime? _asDateTime(Object? value) {
  return value is String ? DateTime.tryParse(value) : null;
}
