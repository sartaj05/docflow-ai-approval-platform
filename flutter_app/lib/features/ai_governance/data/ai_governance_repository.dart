import '../../../core/network/api_client.dart';
import 'ai_governance_models.dart';

class AIGovernanceRepository {
  const AIGovernanceRepository({required this.apiClient, required this.token});

  final ApiClient apiClient;
  final String token;

  Future<AIGovernanceWorkspace> fetchWorkspace({String? modelVersion}) async {
    final responses = await Future.wait([
      apiClient.fetchAIPromptTemplates(token),
      apiClient.fetchAIModelConfigs(token),
      apiClient.fetchAIEvaluations(token),
      apiClient.fetchAIModelDrift(token, modelVersion: modelVersion),
    ]);
    return AIGovernanceWorkspace(
      prompts: (responses[0] as List<Map<String, dynamic>>)
          .map(AIPromptTemplate.fromJson)
          .toList(growable: false),
      models: (responses[1] as List<Map<String, dynamic>>)
          .map(AIModelConfig.fromJson)
          .toList(growable: false),
      evaluations: (responses[2] as List<Map<String, dynamic>>)
          .map(AIEvaluationRun.fromJson)
          .toList(growable: false),
      drift: AIModelDrift.fromJson(responses[3] as Map<String, dynamic>),
    );
  }

  Future<AIPromptTemplate> createPrompt({
    required String name,
    required String systemPrompt,
    required bool isActive,
  }) async {
    final response = await apiClient.createAIPromptTemplate(
      token: token,
      name: name,
      systemPrompt: systemPrompt,
      isActive: isActive,
    );
    return AIPromptTemplate.fromJson(response);
  }

  Future<AIModelConfig> createModel({
    required String provider,
    required String modelName,
    required int? promptId,
    required double temperature,
    required bool isActive,
  }) async {
    final response = await apiClient.createAIModelConfig(
      token: token,
      provider: provider,
      modelName: modelName,
      promptId: promptId,
      temperature: temperature,
      isActive: isActive,
    );
    return AIModelConfig.fromJson(response);
  }

  Future<AIEvaluationRun> submitFeedback({
    required int evaluationId,
    double? score,
    required String feedback,
    required String feedbackLabel,
    required String expectedCategory,
    required String expectedRiskLevel,
  }) async {
    final response = await apiClient.submitAIEvaluationFeedback(
      token: token,
      evaluationId: evaluationId,
      score: score,
      feedback: feedback,
      feedbackLabel: feedbackLabel,
      expectedCategory: expectedCategory,
      expectedRiskLevel: expectedRiskLevel,
    );
    return AIEvaluationRun.fromJson(response);
  }
}
