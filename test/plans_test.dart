import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mindflow_workday/core/network/api_client.dart';
import 'package:mindflow_workday/core/storage/token_storage.dart';
import 'package:mindflow_workday/features/habits/application/get_habits_use_case.dart';
import 'package:mindflow_workday/features/habits/infrastructure/habits_api.dart';
import 'package:mindflow_workday/features/habits/infrastructure/habits_repository_impl.dart';
import 'package:mindflow_workday/features/insights/application/export_report_use_case.dart';
import 'package:mindflow_workday/features/insights/application/get_dashboard_use_case.dart';
import 'package:mindflow_workday/features/insights/infrastructure/analytics_api.dart';
import 'package:mindflow_workday/features/insights/presentation/insights_view_model.dart';
import 'package:mindflow_workday/features/subscriptions/application/change_plan_use_case.dart';
import 'package:mindflow_workday/features/subscriptions/application/get_my_subscription_use_case.dart';
import 'package:mindflow_workday/features/subscriptions/application/get_plans_use_case.dart';
import 'package:mindflow_workday/features/subscriptions/application/start_checkout_use_case.dart';
import 'package:mindflow_workday/features/subscriptions/domain/subscription_plan.dart';
import 'package:mindflow_workday/features/subscriptions/infrastructure/subscriptions_api.dart';
import 'package:mindflow_workday/features/subscriptions/presentation/plans_view_model.dart';

class _Tokens extends TokenStorage {
  @override
  Future<String?> read() async => 'token';
  @override
  Future<void> save(String value) async {}
  @override
  Future<void> clear() async {}
}

http.Response _json(int status, Object body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

ApiClient _client(MockClientHandler handler) =>
    ApiClient(client: MockClient(handler), tokenStorage: _Tokens(), timeout: const Duration(seconds: 5));

/// Backend double: `plan` is what GET /subscriptions/me answers, and
/// `onPlanChange` answers POST /subscriptions/plan.
class _Backend {
  String plan;
  final http.Response Function(String requested) onPlanChange;
  final List<String> calls = [];

  _Backend({required this.plan, required this.onPlanChange});

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path.replaceFirst('/api/v1', '');
    calls.add('${request.method} $path');
    switch ('${request.method} $path') {
      case 'GET /subscriptions/plans':
        return _json(200, [
          {'id': 'freemium', 'price': 0, 'currency': 'USD', 'interval': null},
          {'id': 'premium', 'price': 4.99, 'currency': 'USD', 'interval': 'month'},
        ]);
      case 'GET /subscriptions/me':
        return _json(200, {'plan': plan, 'status': 'active'});
      case 'POST /subscriptions/plan':
        final requested = (jsonDecode(request.body) as Map<String, dynamic>)['plan'] as String;
        final response = onPlanChange(requested);
        if (response.statusCode == 200) plan = requested;
        return response;
      case 'POST /subscriptions/checkout':
        return _json(200, {'checkout_url': 'https://checkout.stripe.com/c/pay/test', 'session_id': 'cs_test'});
    }
    return _json(404, {'error': 'not found'});
  }
}

Future<(PlansViewModel, List<Uri>)> _plans(_Backend backend) async {
  final api = SubscriptionsApi(client: _client(backend.handle));
  final opened = <Uri>[];
  final viewModel = PlansViewModel(
    getPlans: GetPlansUseCase(api: api),
    getMySubscription: GetMySubscriptionUseCase(api: api),
    startCheckout: StartCheckoutUseCase(api: api),
    changePlan: ChangePlanUseCase(api: api),
    openUrl: (uri) async {
      opened.add(uri);
      return true;
    },
  );
  // The constructor starts a refresh; wait until it finishes.
  while (viewModel.isLoading) {
    await Future<void>.delayed(Duration.zero);
  }
  return (viewModel, opened);
}

InsightsViewModel _insights(MockClientHandler handler) {
  final client = _client(handler);
  final analytics = AnalyticsApi(client: client);
  return InsightsViewModel(
    analyticsApi: analytics,
    getDashboard: GetDashboardUseCase(api: analytics),
    getHabits: GetHabitsUseCase(repository: HabitsRepositoryImpl(api: HabitsApi(client: client))),
    exportReport: ExportReportUseCase(api: analytics),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Plan by default', () {
    test('a subscription without a plan counts as premium', () {
      final subscription = CurrentSubscription.fromJson({});

      expect(subscription.plan, 'premium');
      expect(subscription.isPremium, isTrue);
    });

    test('a freemium subscription is not premium', () {
      expect(CurrentSubscription.fromJson({'plan': 'freemium', 'status': 'active'}).isPremium, isFalse);
    });
  });

  group('Premium → Freemium', () {
    test('switches the plan and does not open Stripe', () async {
      final backend = _Backend(plan: 'premium', onPlanChange: (_) => _json(200, {'plan': 'freemium', 'status': 'active'}));
      final (viewModel, opened) = await _plans(backend);

      expect(viewModel.current!.isPremium, isTrue);
      final changed = await viewModel.downgrade();

      expect(changed, isTrue);
      expect(viewModel.current!.isPremium, isFalse);
      expect(viewModel.errorMessage, isNull);
      expect(opened, isEmpty);
      expect(backend.calls, contains('POST /subscriptions/plan'));
      expect(backend.calls, isNot(contains('POST /subscriptions/checkout')));
    });

    test('keeps Premium and shows the server message when the change fails', () async {
      final backend = _Backend(
        plan: 'premium',
        onPlanChange: (_) => _json(502, {'error': 'No se pudo cancelar la suscripción de pago; el plan no se cambió.'}),
      );
      final (viewModel, _) = await _plans(backend);

      final changed = await viewModel.downgrade();

      expect(changed, isFalse);
      expect(viewModel.current!.isPremium, isTrue);
      expect(viewModel.errorMessage, contains('no se cambió'));
      expect(viewModel.isChangingPlan, isFalse);
    });
  });

  group('Freemium → Premium', () {
    test('opens Stripe Checkout when the server requires the payment (409)', () async {
      final backend = _Backend(
        plan: 'freemium',
        onPlanChange: (_) => _json(409, {'error': 'Para volver a Premium se requiere completar el pago.', 'checkout_required': true}),
      );
      final (viewModel, opened) = await _plans(backend);

      await viewModel.upgrade();

      expect(opened.map((u) => u.toString()), ['https://checkout.stripe.com/c/pay/test']);
      expect(viewModel.current!.isPremium, isFalse, reason: 'Premium only after the payment is confirmed');
      expect(viewModel.errorMessage, isNull);
      expect(viewModel.isStartingCheckout, isFalse);
    });

    test('activates Premium directly when the server has no payment gateway', () async {
      final backend = _Backend(plan: 'freemium', onPlanChange: (_) => _json(200, {'plan': 'premium', 'status': 'active'}));
      final (viewModel, opened) = await _plans(backend);

      await viewModel.upgrade();

      expect(viewModel.current!.isPremium, isTrue);
      expect(opened, isEmpty);
      expect(backend.calls, isNot(contains('POST /subscriptions/checkout')));
    });

    test('shows an error and opens nothing when the server fails', () async {
      final backend = _Backend(plan: 'freemium', onPlanChange: (_) => _json(500, {'error': 'Error interno'}));
      final (viewModel, opened) = await _plans(backend);

      await viewModel.upgrade();

      expect(opened, isEmpty);
      expect(viewModel.errorMessage, 'Error interno');
      expect(viewModel.isStartingCheckout, isFalse);
    });
  });

  group('Exporting reports', () {
    test('a 403 means the account is Freemium and asks for Premium', () async {
      final viewModel = _insights((request) async => request.url.path.contains('report')
          ? _json(403, {'error': 'La exportación de reportes es una función Premium.'})
          : _json(500, {'error': 'x'}));

      final path = await viewModel.export(pdf: true);

      expect(path, isNull);
      expect(viewModel.requiresPremium, isTrue);
      expect(viewModel.errorMessage, isNull);
      expect(viewModel.isExporting, isFalse);
    });

    test('another failure is a plain error, not a Premium prompt', () async {
      final viewModel = _insights((request) async => _json(500, {'error': 'boom'}));

      final path = await viewModel.export(pdf: false);

      expect(path, isNull);
      expect(viewModel.requiresPremium, isFalse);
      expect(viewModel.errorMessage, isNotNull);
    });
  });
}
