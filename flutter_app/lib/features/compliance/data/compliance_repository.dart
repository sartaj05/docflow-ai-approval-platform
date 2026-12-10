import '../../../core/network/api_client.dart';
import 'compliance_models.dart';

class ComplianceRepository {
  const ComplianceRepository({
    required this.apiClient,
    required this.token,
    this.canManage = false,
  });

  final ApiClient apiClient;
  final String token;
  final bool canManage;

  Future<ComplianceWorkspace> fetchWorkspace() async {
    final requests = <Future<Object>>[
      apiClient.fetchComplianceSummary(token),
      apiClient.fetchLegalHolds(token),
      apiClient.fetchDsarExports(token),
    ];
    if (canManage) {
      requests.add(apiClient.fetchEvidencePacks(token));
      requests.add(apiClient.fetchAttestationSchedules(token));
    }
    final responses = await Future.wait(requests);
    return ComplianceWorkspace(
      summary: ComplianceSummary.fromJson(responses[0] as Map<String, dynamic>),
      legalHolds: (responses[1] as List<Map<String, dynamic>>)
          .map(LegalHold.fromJson)
          .toList(growable: false),
      dsarExports: (responses[2] as List<Map<String, dynamic>>)
          .map(DataSubjectExport.fromJson)
          .toList(growable: false),
      evidencePacks: canManage
          ? (responses[3] as List<Map<String, dynamic>>)
                .map(ComplianceEvidencePack.fromJson)
                .toList(growable: false)
          : const <ComplianceEvidencePack>[],
      attestationSchedules: canManage
          ? (responses[4] as List<Map<String, dynamic>>)
                .map(ComplianceAttestationSchedule.fromJson)
                .toList(growable: false)
          : const <ComplianceAttestationSchedule>[],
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

  Future<ComplianceEvidencePack> createEvidencePack({
    required String name,
    required String periodStart,
    required String periodEnd,
  }) async {
    final response = await apiClient.createEvidencePack(
      token: token,
      name: name,
      periodStart: periodStart,
      periodEnd: periodEnd,
    );
    return ComplianceEvidencePack.fromJson(response);
  }

  Future<ComplianceAttestationSchedule> createAttestationSchedule({
    required String name,
    required String cadence,
    required List<String> recipientEmails,
  }) async {
    final response = await apiClient.createAttestationSchedule(
      token: token,
      name: name,
      cadence: cadence,
      recipientEmails: recipientEmails,
    );
    return ComplianceAttestationSchedule.fromJson(response);
  }
}
