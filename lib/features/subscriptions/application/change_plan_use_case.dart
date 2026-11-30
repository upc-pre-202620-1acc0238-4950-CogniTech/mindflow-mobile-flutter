import '../domain/subscription_plan.dart';
import '../infrastructure/subscriptions_api.dart';

class ChangePlanUseCase {
  final SubscriptionsApi api;
  ChangePlanUseCase({required this.api});

  Future<CurrentSubscription> execute(String plan) => api.changePlan(plan);
}
