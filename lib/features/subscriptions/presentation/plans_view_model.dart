import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/network/api_exception.dart';
import '../application/change_plan_use_case.dart';
import '../application/get_my_subscription_use_case.dart';
import '../application/get_plans_use_case.dart';
import '../application/start_checkout_use_case.dart';
import '../domain/subscription_plan.dart';

class PlansViewModel extends ChangeNotifier with WidgetsBindingObserver {
  final GetPlansUseCase getPlans;
  final GetMySubscriptionUseCase getMySubscription;
  final StartCheckoutUseCase startCheckout;
  final ChangePlanUseCase changePlan;
  final Future<bool> Function(Uri uri) openUrl;

  PlansViewModel({
    required this.getPlans,
    required this.getMySubscription,
    required this.startCheckout,
    required this.changePlan,
    Future<bool> Function(Uri uri)? openUrl,
  }) : openUrl = openUrl ?? ((uri) => launchUrl(uri, mode: LaunchMode.externalApplication)) {
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  bool isLoading = true;
  bool isStartingCheckout = false;
  bool isChangingPlan = false;
  bool _awaitingCheckoutReturn = false;
  String? errorMessage;
  List<SubscriptionPlan> plans = [];
  CurrentSubscription? current;

  Future<void> refresh() async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      final results = await Future.wait([getPlans.execute(), getMySubscription.execute()]);
      plans = results[0] as List<SubscriptionPlan>;
      current = results[1] as CurrentSubscription;
    } catch (_) {
      errorMessage = 'No se pudieron cargar los planes por ahora.';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Premium → Freemium. It is immediate; the page asks for confirmation first.
  /// Returns true when the plan changed.
  Future<bool> downgrade() async {
    if (isChangingPlan) return false;
    isChangingPlan = true;
    errorMessage = null;
    notifyListeners();
    try {
      current = await changePlan.execute('freemium');
      return true;
    } on ApiException catch (e) {
      errorMessage = e.isOffline ? 'Sin conexión. Intenta de nuevo.' : e.message;
      return false;
    } catch (_) {
      errorMessage = 'No se pudo cambiar el plan. Intenta de nuevo.';
      return false;
    } finally {
      isChangingPlan = false;
      notifyListeners();
    }
  }

  /// Freemium → Premium. The server answers 409 when the payment is required,
  /// and then Stripe Checkout opens; when it has no payment gateway it
  /// activates Premium directly.
  Future<void> upgrade() async {
    isStartingCheckout = true;
    errorMessage = null;
    notifyListeners();
    try {
      try {
        current = await changePlan.execute('premium');
      } on ApiException catch (e) {
        if (e.statusCode != 409) rethrow;
        final url = await startCheckout.execute();
        _awaitingCheckoutReturn = true;
        await openUrl(Uri.parse(url));
      }
    } on ApiException catch (e) {
      errorMessage = e.isOffline ? 'Sin conexión. Intenta de nuevo.' : e.message;
    } catch (_) {
      errorMessage = 'No se pudo iniciar el pago. Intenta de nuevo.';
    } finally {
      isStartingCheckout = false;
      notifyListeners();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _awaitingCheckoutReturn) {
      _awaitingCheckoutReturn = false;
      refresh();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
