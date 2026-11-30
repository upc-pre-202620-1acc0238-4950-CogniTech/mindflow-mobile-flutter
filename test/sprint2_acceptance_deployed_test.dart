// Pruebas de aceptación de las User Stories del Sprint 2 contra el backend DESPLEGADO en Railway.
//
// Cada ejecución crea una cuenta de prueba nueva, recorre los flujos de las historias con los
// ViewModels y el cliente de API reales de la aplicación, y elimina la cuenta al terminar.
// También confirma que el servicio desplegado tiene los cambios más recientes (plan Premium por
// defecto, cambio de plan, exportación solo Premium, resumen semanal y nube de palabras).
//
// No corren con `flutter test` a secas porque llaman a un servicio real:
//   flutter test --dart-define=RUN_DEPLOYED=true test/sprint2_acceptance_deployed_test.dart
// Para apuntar a otro servidor: --dart-define=API_BASE_URL=http://10.0.2.2:5080/api/v1
@Timeout(Duration(minutes: 5))
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindflow_workday/core/network/api_client.dart';
import 'package:mindflow_workday/core/network/api_exception.dart';
import 'package:mindflow_workday/core/storage/token_storage.dart';
import 'package:mindflow_workday/core/theme/app_theme.dart';
import 'package:mindflow_workday/features/ai_feedback/application/submit_ai_feedback_use_case.dart';
import 'package:mindflow_workday/features/habits/application/create_habit_use_case.dart';
import 'package:mindflow_workday/features/habits/application/delete_habit_use_case.dart';
import 'package:mindflow_workday/features/habits/application/get_habit_logs_use_case.dart';
import 'package:mindflow_workday/features/habits/application/get_habits_use_case.dart';
import 'package:mindflow_workday/features/habits/application/toggle_habit_today_use_case.dart';
import 'package:mindflow_workday/features/habits/infrastructure/habits_api.dart';
import 'package:mindflow_workday/features/habits/infrastructure/habits_repository_impl.dart';
import 'package:mindflow_workday/features/habits/presentation/habits_view_model.dart';
import 'package:mindflow_workday/features/insights/application/export_report_use_case.dart';
import 'package:mindflow_workday/features/insights/application/get_dashboard_use_case.dart';
import 'package:mindflow_workday/features/insights/infrastructure/analytics_api.dart';
import 'package:mindflow_workday/features/insights/presentation/insights_view_model.dart';
import 'package:mindflow_workday/features/journal/application/get_journal_entries_use_case.dart';
import 'package:mindflow_workday/features/journal/domain/journal_entry.dart';
import 'package:mindflow_workday/features/journal/infrastructure/journal_api.dart';
import 'package:mindflow_workday/features/journal/infrastructure/journal_repository_impl.dart';
import 'package:mindflow_workday/features/journal/presentation/journal_calendar_view.dart';
import 'package:mindflow_workday/features/journal/presentation/journal_list_view_model.dart';
import 'package:mindflow_workday/features/profile/application/delete_account_use_case.dart';
import 'package:mindflow_workday/features/profile/application/get_profile_use_case.dart';
import 'package:mindflow_workday/features/profile/application/update_profile_use_case.dart';
import 'package:mindflow_workday/features/profile/infrastructure/profile_api.dart';
import 'package:mindflow_workday/features/profile/presentation/profile_view_model.dart';
import 'package:mindflow_workday/features/settings/infrastructure/pin_api.dart';
import 'package:mindflow_workday/features/subscriptions/infrastructure/subscriptions_api.dart';
import 'package:mindflow_workday/features/support/application/create_ticket_use_case.dart';
import 'package:mindflow_workday/features/support/application/get_ticket_use_case.dart';
import 'package:mindflow_workday/features/support/application/get_tickets_use_case.dart';
import 'package:mindflow_workday/features/support/application/send_ticket_message_use_case.dart';
import 'package:mindflow_workday/features/support/infrastructure/support_api.dart';
import 'package:mindflow_workday/features/support/presentation/support_view_model.dart';
import 'package:mindflow_workday/features/support/presentation/ticket_detail_view_model.dart';
import 'package:mindflow_workday/features/wellness/application/run_stress_check_use_case.dart';

const _runDeployed = bool.fromEnvironment('RUN_DEPLOYED');
const _skipReason = 'Llama al backend desplegado: flutter test --dart-define=RUN_DEPLOYED=true';

class _Tokens extends TokenStorage {
  String? token;
  @override
  Future<String?> read() async => token;
  @override
  Future<void> save(String value) async => token = value;
  @override
  Future<void> clear() async => token = null;
}

class _NoFeedback implements SubmitAiFeedbackUseCase {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _NoStress implements RunStressCheckUseCase {
  @override
  dynamic noSuchMethod(Invocation invocation) async => false;
}

Future<void> _settle([int ms = 1500]) => Future<void>.delayed(Duration(milliseconds: ms));

/// Espera a que un ViewModel termine su carga inicial.
Future<void> _until(bool Function() done, {int seconds = 60}) async {
  final limit = DateTime.now().add(Duration(seconds: seconds));
  while (!done() && DateTime.now().isBefore(limit)) {
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Sprint 2 contra el backend desplegado', () {
    final tokens = _Tokens();
    late ApiClient client;
    var accountDeleted = false;
    var entries = <JournalEntry>[];

    setUpAll(() async {
      HttpOverrides.global = null; // flutter_test bloquea la red por defecto
      client = ApiClient(tokenStorage: tokens);
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final email = 'sprint2-e2e-$stamp@example.com';
      final password = 'E2e-Sprint2-$stamp-Ok!';
      await client.post('/users/sign-up', body: {'email': email, 'password': password, 'name': 'Prueba Sprint 2'}, auth: false);
      final session = await client.post('/users/sign-in', body: {'email': email, 'password': password}, auth: false)
          as Map<String, dynamic>;
      await tokens.save(session['token'] as String);
    });

    tearDownAll(() async {
      if (!accountDeleted && tokens.token != null) {
        try {
          await client.delete('/users');
        } catch (_) {}
      }
    });

    test('el servicio desplegado responde y tiene la cuenta de prueba en Premium por defecto', () async {
      final subscription = await SubscriptionsApi(client: client).getMine();

      expect(subscription.plan, 'premium', reason: 'toda cuenta nueva nace en Premium');
    });

    test('US04: configura el PIN, lo verifica y lo desactiva', () async {
      final api = PinApi(client: client);

      expect(await api.status(), isFalse);
      await api.set('4821');
      expect(await api.status(), isTrue);
      expect(await api.verify('4821'), isTrue);
      expect(await api.verify('0000'), isFalse);
      await api.remove();
      expect(await api.status(), isFalse);
    });

    test('US05: edita el perfil y el cambio persiste en el servidor', () async {
      final api = ProfileApi(client: client);
      final viewModel = ProfileViewModel(
        getProfile: GetProfileUseCase(api: api),
        updateProfile: UpdateProfileUseCase(api: api),
        deleteAccount: DeleteAccountUseCase(api: api),
      );
      await _until(() => !viewModel.isLoading);

      expect(await viewModel.save(name: 'Ana Prueba', occupation: 'Estudiante'), isTrue);

      final reloaded = await api.getProfile();
      expect(reloaded.name, 'Ana Prueba');
      expect(reloaded.occupation, 'Estudiante');
    });

    test('US16: la búsqueda por palabra clave filtra las entradas en el servidor', () async {
      final journal = JournalApi(client: client);
      await journal.createEntry(
          title: 'Examen final', content: 'Estudié toda la noche para el examen de cálculo', category: 'Aprendizaje', sentiment: 'negative');
      await journal.createEntry(
          title: 'Paseo', content: 'Caminé por el parque y me sentí tranquilo', category: 'Salud', sentiment: 'positive');
      final viewModel = JournalListViewModel(
          getEntries: GetJournalEntriesUseCase(repository: JournalRepositoryImpl(api: journal)));
      await _until(() => !viewModel.isLoading);
      expect(viewModel.allEntries.length, greaterThanOrEqualTo(2));
      entries = List.of(viewModel.allEntries);

      viewModel.onSearchChanged('examen');
      await _settle(4000);
      await _until(() => !viewModel.isLoading);

      expect(viewModel.filteredEntries.map((e) => e.title), contains('Examen final'));
      expect(viewModel.filteredEntries.map((e) => e.title), isNot(contains('Paseo')));
      viewModel.dispose();
    });

    testWidgets('US17: el calendario muestra las entradas del día con su estado de ánimo', (tester) async {
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      expect(entries, isNotEmpty, reason: 'las entradas vienen del servidor, creadas en la prueba anterior');

      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: JournalCalendarView(entries: entries)),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Examen final'), findsWidgets);
      expect(find.text('Paseo'), findsWidgets);
    });

    test('US21 y US22: crea un hábito, lo marca como cumplido hoy y lo desmarca', () async {
      final repository = HabitsRepositoryImpl(api: HabitsApi(client: client));
      final viewModel = HabitsViewModel(
        getHabits: GetHabitsUseCase(repository: repository),
        getLogs: GetHabitLogsUseCase(repository: repository),
        createHabit: CreateHabitUseCase(repository: repository),
        deleteHabit: DeleteHabitUseCase(repository: repository),
        toggleToday: ToggleHabitTodayUseCase(repository: repository),
        submitAiFeedback: _NoFeedback(),
        runStressCheck: _NoStress(),
      );
      await _until(() => !viewModel.isLoading);

      expect(await viewModel.addHabit(name: 'Caminar 15 minutos', category: 'Salud física', frequency: 'Diario'), isTrue);
      final habit = viewModel.habits.singleWhere((h) => h.name == 'Caminar 15 minutos');
      expect(habit.category, 'Salud física');
      expect(viewModel.doneTodayCount, 0);

      await viewModel.toggleHabit(habit);
      expect(viewModel.doneTodayCount, 1, reason: 'el cumplimiento de hoy queda registrado en el servidor');

      await viewModel.toggleHabit(habit);
      expect(viewModel.doneTodayCount, 0, reason: 'desmarcar elimina el registro de hoy');
    });

    test('US31: el panel de analíticas refleja las entradas del servidor y cambia de periodo', () async {
      final analytics = AnalyticsApi(client: client);
      final repository = HabitsRepositoryImpl(api: HabitsApi(client: client));
      final viewModel = InsightsViewModel(
        analyticsApi: analytics,
        getDashboard: GetDashboardUseCase(api: analytics),
        getHabits: GetHabitsUseCase(repository: repository),
        exportReport: ExportReportUseCase(api: analytics),
      );
      await _until(() => !viewModel.isLoading);

      expect(viewModel.dashboard, isNotNull);
      expect(viewModel.dashboard!.journalEntries, greaterThanOrEqualTo(2));
      expect(viewModel.dashboard!.sentiments.keys, containsAll(['positive', 'negative']));

      await viewModel.selectRange(0); // Semana
      expect(viewModel.dashboard, isNotNull);
      expect(viewModel.dashboard!.journalEntries, greaterThanOrEqualTo(2));
    });

    test('US37: crea un ticket, aparece en Mis tickets y se responde en su conversación', () async {
      final api = SupportApi(client: client);
      final support = SupportViewModel(getTickets: GetTicketsUseCase(api: api), createTicket: CreateTicketUseCase(api: api));
      await _until(() => !support.isLoading);
      expect(support.tickets, isEmpty);

      expect(await support.sendTicket('No puedo cambiar mi PIN en la prueba de aceptación'), isTrue);
      expect(support.tickets, hasLength(1));

      final detail = TicketDetailViewModel(getTicket: GetTicketUseCase(api: api), sendMessage: SendTicketMessageUseCase(api: api));
      await detail.load(support.lastCreated!.id);
      expect(detail.ticket!.messages, hasLength(1));

      await detail.reply('Sigue igual después de reiniciar');

      expect(detail.ticket!.messages, hasLength(2));
      expect(detail.ticket!.messages.last.body, 'Sigue igual después de reiniciar');
    });

    test('analíticas con IA del Sprint 3: el servicio desplegado entrega el resumen semanal y la nube de palabras', () async {
      final analytics = AnalyticsApi(client: client);
      final now = DateTime.now();

      final summary = await analytics.getWeeklySummary();
      final words = await analytics.getWordCloud(from: now.subtract(const Duration(days: 30)), to: now);

      expect(summary, isNotNull);
      expect(words, isNotEmpty, reason: 'las entradas de la prueba aportan palabras a la nube');
    });

    test('planes: bajar a Freemium bloquea la exportación y volver a Premium exige el pago (Stripe)', () async {
      final subscriptions = SubscriptionsApi(client: client);
      final analytics = AnalyticsApi(client: client);

      expect(await analytics.downloadCsv(), isNotEmpty, reason: 'Premium exporta');

      final freemium = await subscriptions.changePlan('freemium');
      expect(freemium.isPremium, isFalse);
      await expectLater(analytics.downloadCsv(), throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)));
      await expectLater(analytics.downloadPdf(), throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)));
      expect((await analytics.getDashboard(from: DateTime.now().subtract(const Duration(days: 7)), to: DateTime.now())).journalEntries,
          greaterThanOrEqualTo(2), reason: 'el resto de las funciones sigue disponible');

      await expectLater(subscriptions.changePlan('premium'), throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 409)));
      final checkoutUrl = await subscriptions.startCheckout();
      expect(checkoutUrl, startsWith('https://checkout.stripe.com/'));
      expect((await subscriptions.getMine()).isPremium, isFalse, reason: 'abrir el pago sin pagar no activa Premium');
    });

    test('US07: elimina la cuenta y la sesión deja de ser válida', () async {
      final api = ProfileApi(client: client);
      final viewModel = ProfileViewModel(
        getProfile: GetProfileUseCase(api: api),
        updateProfile: UpdateProfileUseCase(api: api),
        deleteAccount: DeleteAccountUseCase(api: api),
      );
      await _until(() => !viewModel.isLoading);

      expect(await viewModel.delete(), isTrue);
      accountDeleted = true;

      await expectLater(api.getProfile(), throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', anyOf(401, 404))));
    });
  }, skip: _runDeployed ? false : _skipReason);
}
