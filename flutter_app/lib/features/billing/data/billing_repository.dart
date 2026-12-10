import '../../../core/network/api_client.dart';
import 'billing_models.dart';

class BillingRepository {
  const BillingRepository({required this.apiClient, required this.token});

  final ApiClient apiClient;
  final String token;

  Future<BillingWorkspace> fetchWorkspace() async {
    final responses = await Future.wait<Object>([
      apiClient.fetchBillingPlans(token),
      apiClient.fetchBillingSubscription(token),
      apiClient.fetchBillingUsage(token),
    ]);
    final rawSubscription = responses[1] as Map<String, dynamic>;
    final rawPlans = responses[0] as List<Map<String, dynamic>>;
    return BillingWorkspace(
      plans: rawPlans.map(BillingPlan.fromJson).toList(growable: false),
      subscription: _subscriptionFrom(rawSubscription['subscription']),
      usage: BillingUsage.fromJson(responses[2] as Map<String, dynamic>),
    );
  }

  Future<BillingSubscription> updateSubscription({
    required String planCode,
    String? status,
    String? externalCustomerId,
  }) async {
    final response = await apiClient.updateBillingSubscription(
      token: token,
      planCode: planCode,
      status: status,
      externalCustomerId: externalCustomerId,
    );
    return BillingSubscription.fromJson(response);
  }
}

BillingSubscription? _subscriptionFrom(Object? value) {
  return value is Map<String, dynamic>
      ? BillingSubscription.fromJson(value)
      : null;
}
