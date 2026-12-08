import '../../requests/data/request_models.dart';

class AdminWorkspace {
  const AdminWorkspace({
    required this.workflows,
    required this.departments,
    required this.policies,
  });

  final List<WorkflowOption> workflows;
  final List<DepartmentOption> departments;
  final List<PolicySummary> policies;
}

class PolicySummary {
  const PolicySummary({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.minAmount,
    required this.maxAmount,
    required this.riskLevel,
    required this.priority,
    required this.workflow,
    required this.isActive,
    required this.priorityOrder,
  });

  final int id;
  final String name;
  final String description;
  final String category;
  final String? minAmount;
  final String? maxAmount;
  final String? riskLevel;
  final String? priority;
  final String? workflow;
  final bool isActive;
  final int priorityOrder;

  factory PolicySummary.fromJson(Map<String, dynamic> json) {
    return PolicySummary(
      id: _asInt(json['id']),
      name: _asString(json['name']),
      description: _asString(json['description']),
      category: _asString(json['category']),
      minAmount: _asNullableString(json['min_amount']),
      maxAmount: _asNullableString(json['max_amount']),
      riskLevel: _asNullableString(json['risk_level']),
      priority: _asNullableString(json['priority']),
      workflow: _asNullableString(json['workflow']),
      isActive: json['is_active'] == true,
      priorityOrder: _asInt(json['priority_order']),
    );
  }
}

class PolicySimulationResult {
  const PolicySimulationResult({
    required this.inputs,
    required this.matchedPolicy,
    required this.evaluations,
  });

  final Map<String, dynamic> inputs;
  final Map<String, dynamic>? matchedPolicy;
  final List<Map<String, dynamic>> evaluations;

  factory PolicySimulationResult.fromJson(Map<String, dynamic> json) {
    final rawEvaluations = json['evaluations'];
    return PolicySimulationResult(
      inputs: _asMap(json['inputs']),
      matchedPolicy: json['matched_policy'] is Map<String, dynamic>
          ? json['matched_policy'] as Map<String, dynamic>
          : null,
      evaluations: rawEvaluations is List
          ? rawEvaluations.whereType<Map<String, dynamic>>().toList(
              growable: false,
            )
          : const <Map<String, dynamic>>[],
    );
  }
}

Map<String, dynamic> _asMap(Object? value) {
  return value is Map<String, dynamic> ? value : const <String, dynamic>{};
}

int _asInt(Object? value) => value is int ? value : int.tryParse('$value') ?? 0;

String _asString(Object? value) => value is String ? value : '';

String? _asNullableString(Object? value) {
  return value is String && value.trim().isNotEmpty ? value : null;
}
