import '../../../core/network/api_client.dart';
import 'document_security_models.dart';

class DocumentSecurityRepository {
  const DocumentSecurityRepository({
    required this.apiClient,
    required this.token,
  });

  final ApiClient apiClient;
  final String token;

  Future<DocumentSecurityPolicy> fetchPolicy() async {
    final response = await apiClient.fetchDocumentSecurityPolicy(token);
    return DocumentSecurityPolicy.fromJson(response);
  }

  Future<DocumentSecurityPolicy> updatePolicy({
    required bool watermarkEnabled,
    required String watermarkText,
    required bool requireDlpScan,
    required bool blockDownloadOnDlp,
    required List<String> allowedDownloadRoles,
  }) async {
    final response = await apiClient.updateDocumentSecurityPolicy(
      token: token,
      watermarkEnabled: watermarkEnabled,
      watermarkText: watermarkText,
      requireDlpScan: requireDlpScan,
      blockDownloadOnDlp: blockDownloadOnDlp,
      allowedDownloadRoles: allowedDownloadRoles,
    );
    return DocumentSecurityPolicy.fromJson(response);
  }
}
