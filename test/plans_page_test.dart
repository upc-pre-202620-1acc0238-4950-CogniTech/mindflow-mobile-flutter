import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mindflow_workday/core/network/api_client.dart';
import 'package:mindflow_workday/core/storage/token_storage.dart';
import 'package:mindflow_workday/core/theme/app_theme.dart';
import 'package:mindflow_workday/features/subscriptions/application/change_plan_use_case.dart';
import 'package:mindflow_workday/features/subscriptions/application/get_my_subscription_use_case.dart';
import 'package:mindflow_workday/features/subscriptions/application/get_plans_use_case.dart';
import 'package:mindflow_workday/features/subscriptions/application/start_checkout_use_case.dart';
import 'package:mindflow_workday/features/subscriptions/infrastructure/subscriptions_api.dart';
import 'package:mindflow_workday/features/subscriptions/presentation/plans_page.dart';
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

void main() {
  final getIt = GetIt.instance;
  late String plan;
  late List<String> calls;

  setUp(() async {
    await getIt.reset();
    plan = 'premium';
    calls = [];
    final client = ApiClient(
      client: MockClient((request) async {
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
            plan = (jsonDecode(request.body) as Map<String, dynamic>)['plan'] as String;
            return _json(200, {'plan': plan, 'status': 'active'});
        }
        return _json(404, {'error': 'not found'});
      }),
      tokenStorage: _Tokens(),
      timeout: const Duration(seconds: 5),
    );
    final api = SubscriptionsApi(client: client);
    getIt.registerFactory<PlansViewModel>(() => PlansViewModel(
          getPlans: GetPlansUseCase(api: api),
          getMySubscription: GetMySubscriptionUseCase(api: api),
          startCheckout: StartCheckoutUseCase(api: api),
          changePlan: ChangePlanUseCase(api: api),
          openUrl: (_) async => true,
        ));
  });

  tearDown(() async => getIt.reset());

  Future<void> openPlans(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: const PlansPage()));
    await tester.pumpAndSettle();
  }

  testWidgets('Premium account: Freemium lists no export, Premium does', (tester) async {
    await openPlans(tester);

    expect(find.text('Cambiar a Freemium'), findsOneWidget);
    expect(find.text('Mejorar a Premium'), findsNothing);
    expect(find.text('Exportación de reportes en PDF y CSV'), findsOneWidget);
    expect(find.text('Exportación en PDF y CSV'), findsNothing);
  });

  testWidgets('going down to Freemium asks for confirmation first', (tester) async {
    await openPlans(tester);

    await tester.tap(find.text('Cambiar a Freemium'));
    await tester.pumpAndSettle();

    expect(find.text('¿Cambiar a Freemium?'), findsOneWidget);
    expect(calls, isNot(contains('POST /subscriptions/plan')), reason: 'nothing is sent before confirming');
  });

  testWidgets('cancelling the confirmation keeps Premium', (tester) async {
    await openPlans(tester);

    await tester.tap(find.text('Cambiar a Freemium'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    expect(calls, isNot(contains('POST /subscriptions/plan')));
    expect(plan, 'premium');
    expect(find.text('Cambiar a Freemium'), findsOneWidget);
  });

  testWidgets('confirming switches to Freemium and offers Premium again', (tester) async {
    await openPlans(tester);

    await tester.tap(find.text('Cambiar a Freemium'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Cambiar a Freemium'));
    await tester.pumpAndSettle();

    expect(calls, contains('POST /subscriptions/plan'));
    expect(plan, 'freemium');
    expect(find.text('Mejorar a Premium'), findsOneWidget);
    expect(find.text('Cambiar a Freemium'), findsNothing);
  });
}
