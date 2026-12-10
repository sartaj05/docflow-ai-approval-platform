class BillingWorkspace {
  const BillingWorkspace({
    required this.plans,
    required this.subscription,
    required this.usage,
  });

  final List<BillingPlan> plans;
  final BillingSubscription? subscription;
  final BillingUsage usage;
}

class BillingPlan {
  const BillingPlan({
    required this.code,
    required this.name,
    required this.monthlyPrice,
    required this.quotas,
  });

  final String code;
  final String name;
  final String monthlyPrice;
  final Map<String, dynamic> quotas;

  factory BillingPlan.fromJson(Map<String, dynamic> json) {
    return BillingPlan(
      code: _asString(json['code']),
      name: _asString(json['name']),
      monthlyPrice: _asString(json['monthly_price']),
      quotas: _asMap(json['quotas']),
    );
  }

  int? quotaFor(String metric) {
    final value = quotas[metric];
    if (value == null) return null;
    return int.tryParse('$value');
  }
}

class BillingSubscription {
  const BillingSubscription({
    required this.id,
    required this.planCode,
    required this.status,
    required this.renewalAt,
    required this.externalCustomerId,
  });

  final int id;
  final String planCode;
  final String status;
  final DateTime? renewalAt;
  final String externalCustomerId;

  factory BillingSubscription.fromJson(Map<String, dynamic> json) {
    return BillingSubscription(
      id: _asInt(json['id']),
      planCode: _asString(json['plan'] ?? json['plan_code']),
      status: _asString(json['status']),
      renewalAt: _asDate(json['renewal_at']),
      externalCustomerId: _asString(json['external_customer_id']),
    );
  }
}

class BillingUsage {
  const BillingUsage({
    required this.periodStart,
    required this.periodEnd,
    required this.metrics,
  });

  final DateTime? periodStart;
  final DateTime? periodEnd;
  final List<BillingMetric> metrics;

  factory BillingUsage.fromJson(Map<String, dynamic> json) {
    final rawMetrics = json['metrics'];
    return BillingUsage(
      periodStart: _asDate(json['period_start']),
      periodEnd: _asDate(json['period_end']),
      metrics: rawMetrics is List
          ? rawMetrics
                .whereType<Map<String, dynamic>>()
                .map(BillingMetric.fromJson)
                .toList(growable: false)
          : const <BillingMetric>[],
    );
  }
}

class BillingMetric {
  const BillingMetric({
    required this.metric,
    required this.used,
    required this.quota,
  });

  final String metric;
  final int used;
  final int? quota;

  factory BillingMetric.fromJson(Map<String, dynamic> json) {
    return BillingMetric(
      metric: _asString(json['metric']),
      used: _asInt(json['used']),
      quota: _asNullableInt(json['quota']),
    );
  }

  int? get remaining => quota == null ? null : quota! - used;
}

Map<String, dynamic> _asMap(Object? value) {
  return value is Map<String, dynamic> ? value : const <String, dynamic>{};
}

int _asInt(Object? value) => int.tryParse('$value') ?? 0;

int? _asNullableInt(Object? value) {
  if (value == null) return null;
  return int.tryParse('$value');
}

String _asString(Object? value) => value is String ? value : '';

DateTime? _asDate(Object? value) {
  return value is String ? DateTime.tryParse(value) : null;
}
