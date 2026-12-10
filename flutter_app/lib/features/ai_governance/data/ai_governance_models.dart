class AIGovernanceWorkspace {
  const AIGovernanceWorkspace({
    required this.prompts,
    required this.models,
    required this.evaluations,
    required this.drift,
  });

  final List<AIPromptTemplate> prompts;
  final List<AIModelConfig> models;
  final List<AIEvaluationRun> evaluations;
  final AIModelDrift drift;
}

class AIPromptTemplate {
  const AIPromptTemplate({
    required this.id,
    required this.name,
    required this.version,
    required this.systemPrompt,
    required this.isActive,
    required this.createdAt,
  });

  final int id;
  final String name;
  final int version;
  final String systemPrompt;
  final bool isActive;
  final DateTime? createdAt;

  factory AIPromptTemplate.fromJson(Map<String, dynamic> json) {
    return AIPromptTemplate(
      id: _asInt(json['id']),
      name: _asString(json['name']),
      version: _asInt(json['version']),
      systemPrompt: _asString(json['system_prompt']),
      isActive: json['is_active'] == true,
      createdAt: _asDateTime(json['created_at']),
    );
  }
}

class AIModelConfig {
  const AIModelConfig({
    required this.id,
    required this.provider,
    required this.modelName,
    required this.promptId,
    required this.temperature,
    required this.isActive,
    required this.createdAt,
  });

  final int id;
  final String provider;
  final String modelName;
  final int? promptId;
  final double temperature;
  final bool isActive;
  final DateTime? createdAt;

  factory AIModelConfig.fromJson(Map<String, dynamic> json) {
    return AIModelConfig(
      id: _asInt(json['id']),
      provider: _asString(json['provider']),
      modelName: _asString(json['model_name']),
      promptId: _asNullableInt(json['prompt_id']),
      temperature: _asDouble(json['temperature']),
      isActive: json['is_active'] == true,
      createdAt: _asDateTime(json['created_at']),
    );
  }
}

class AIEvaluationRun {
  const AIEvaluationRun({
    required this.id,
    required this.attachmentId,
    required this.modelVersion,
    required this.promptVersion,
    required this.status,
    required this.score,
    required this.feedback,
    required this.feedbackLabel,
    required this.expectedCategory,
    required this.expectedRiskLevel,
    required this.isCorrect,
    required this.reviewedAt,
    required this.createdAt,
  });

  final int id;
  final int attachmentId;
  final String modelVersion;
  final String promptVersion;
  final String status;
  final double? score;
  final String feedback;
  final String feedbackLabel;
  final String expectedCategory;
  final String expectedRiskLevel;
  final bool? isCorrect;
  final DateTime? reviewedAt;
  final DateTime? createdAt;

  factory AIEvaluationRun.fromJson(Map<String, dynamic> json) {
    return AIEvaluationRun(
      id: _asInt(json['id']),
      attachmentId: _asInt(json['attachment_id']),
      modelVersion: _asString(json['model_version']),
      promptVersion: _asString(json['prompt_version']),
      status: _asString(json['status']),
      score: _asNullableDouble(json['score']),
      feedback: _asString(json['feedback']),
      feedbackLabel: _asString(json['feedback_label']),
      expectedCategory: _asString(json['expected_category']),
      expectedRiskLevel: _asString(json['expected_risk_level']),
      isCorrect: json['is_correct'] is bool ? json['is_correct'] as bool : null,
      reviewedAt: _asDateTime(json['reviewed_at']),
      createdAt: _asDateTime(json['created_at']),
    );
  }
}

class AIModelDrift {
  const AIModelDrift({
    required this.id,
    required this.modelVersion,
    required this.evaluationCount,
    required this.reviewedCount,
    required this.disagreementCount,
    required this.disagreementRate,
    required this.averageScore,
    required this.computedAt,
  });

  final int id;
  final String modelVersion;
  final int evaluationCount;
  final int reviewedCount;
  final int disagreementCount;
  final double disagreementRate;
  final double? averageScore;
  final DateTime? computedAt;

  factory AIModelDrift.fromJson(Map<String, dynamic> json) {
    return AIModelDrift(
      id: _asInt(json['id']),
      modelVersion: _asString(json['model_version']),
      evaluationCount: _asInt(json['evaluation_count']),
      reviewedCount: _asInt(json['reviewed_count']),
      disagreementCount: _asInt(json['disagreement_count']),
      disagreementRate: _asDouble(json['disagreement_rate']),
      averageScore: _asNullableDouble(json['average_score']),
      computedAt: _asDateTime(json['computed_at']),
    );
  }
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

double? _asNullableDouble(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse('$value');
}

String _asString(Object? value) => value is String ? value : '';

DateTime? _asDateTime(Object? value) {
  return value is String ? DateTime.tryParse(value) : null;
}
