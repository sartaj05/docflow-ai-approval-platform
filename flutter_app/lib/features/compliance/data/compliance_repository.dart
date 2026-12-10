import '../../../core/network/api_client.dart';
import 'compliance_models.dart';

class ComplianceRepository {
  const ComplianceRepository({required this.apiClient, required this.token});

  final ApiClient apiClient;
  final String token;

  Future<ComplianceWorkspace> fetchWorkspace() async {
    final responses = await Future.wait([
      apiClient.fetchComplianceSummary(token),
      apiClient.fetchLegalHolds(token),
      apiClient.fetchDsarExports(token),
    ]);
    return ComplianceWorkspace(
      summary: ComplianceSummary.fromJson(responses[0] as Map<String, dynamic>),
      legalHolds: (responses[1] as List<Map<String, dynamic>>)
          .map(LegalHold.fromJson)
          .toList(growable: false),
      dsarExports: (responses[2] as List<Map<String, dynamic>>)
          .map(DataSubjectExport.fromJson)
          .toList(growable: false),
    );
  }

  Future<LegalHold> createLegalHold({
    required String name,
    required String reason,
    required String scope,
    int? documentRequestId,
  }) async {
    final response = await apiClient.createLegalHold(
      token: token,
      name: name,
      reason: reason,
      scope: scope,
      documentRequestId: documentRequestId,
    );
    return LegalHold.fromJson(response);
  }

  Future<LegalHold> releaseLegalHold(int holdId) async {
    final response = await apiClient.releaseLegalHold(
      token: token,
      holdId: holdId,
    );
    return LegalHold.fromJson(response);
  }

  Future<DataSubjectExport> createDsarExport({required String email}) async {
    final response = await apiClient.createDsarExport(
      token: token,
      email: email,
    );
    return DataSubjectExport.fromJson(response);
  }
}
