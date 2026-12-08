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

String? _asNullableString(Object? value) {
  return value is String && value.trim().isNotEmpty ? value : null;
}

DateTime? _asDateTime(Object? value) {
  return value is String ? DateTime.tryParse(value) : null;
}
