class DocumentSecurityPolicy {
  const DocumentSecurityPolicy({
    required this.id,
    required this.organizationId,
    required this.watermarkEnabled,
    required this.watermarkText,
    required this.requireDlpScan,
    required this.blockDownloadOnDlp,
    required this.allowedDownloadRoles,
    required this.updatedAt,
  });

  final int id;
  final int organizationId;
  final bool watermarkEnabled;
  final String watermarkText;
  final bool requireDlpScan;
  final bool blockDownloadOnDlp;
  final List<String> allowedDownloadRoles;
  final DateTime? updatedAt;

  factory DocumentSecurityPolicy.fromJson(Map<String, dynamic> json) {
    final roles = json['allowed_download_roles'];
    return DocumentSecurityPolicy(
      id: _asInt(json['id']),
      organizationId: _asInt(json['organization_id']),
      watermarkEnabled: json['watermark_enabled'] == true,
      watermarkText: _asString(json['watermark_text']),
      requireDlpScan: json['require_dlp_scan'] == true,
      blockDownloadOnDlp: json['block_download_on_dlp'] == true,
      allowedDownloadRoles: roles is List
          ? roles.whereType<String>().toList(growable: false)
          : const <String>[],
      updatedAt: _asDateTime(json['updated_at']),
    );
  }
}

class DlpScan {
  const DlpScan({
    required this.attachmentId,
    required this.status,
    required this.findingCount,
    required this.findings,
    required this.scannedAt,
  });

  final int attachmentId;
  final String status;
  final int findingCount;
  final List<dynamic> findings;
  final DateTime? scannedAt;

  factory DlpScan.fromJson(Map<String, dynamic> json) {
    final findings = json['findings'];
    return DlpScan(
      attachmentId: _asInt(json['attachment_id']),
      status: _asString(json['status']),
      findingCount: _asInt(json['finding_count']),
      findings: findings is List ? List<dynamic>.from(findings) : const [],
      scannedAt: _asDateTime(json['scanned_at']),
    );
  }
}

int _asInt(Object? value) => value is int ? value : int.tryParse('$value') ?? 0;

String _asString(Object? value) => value is String ? value : '';

DateTime? _asDateTime(Object? value) {
  return value is String ? DateTime.tryParse(value) : null;
}
