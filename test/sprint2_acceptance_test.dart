// Pruebas de aceptación de las User Stories del Sprint 2 (US04, US05, US07, US16, US17,
// US21, US22, US31 y US37). Cada una recorre el flujo de la historia con el ViewModel y el
// cliente de API reales de la aplicación, contra un servidor simulado con estado.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mindflow_workday/core/network/api_client.dart';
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
import 'package:mindflow_workday/features/support/application/create_ticket_use_case.dart';
import 'package:mindflow_workday/features/support/application/get_ticket_use_case.dart';
import 'package:mindflow_workday/features/support/application/get_tickets_use_case.dart';
import 'package:mindflow_workday/features/support/application/send_ticket_message_use_case.dart';
import 'package:mindflow_workday/features/support/infrastructure/support_api.dart';
import 'package:mindflow_workday/features/support/presentation/support_view_model.dart';
import 'package:mindflow_workday/features/support/presentation/ticket_detail_view_model.dart';
import 'package:mindflow_workday/features/wellness/application/run_stress_check_use_case.dart';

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

String _day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Servidor simulado con el estado mínimo que necesitan las historias del Sprint 2.
class _Server {
  String? pin;
  Map<String, dynamic> profile = {'id': 1, 'email': 'ana@example.com', 'name': 'Ana', 'occupation': 'Estudiante'};
  bool accountDeleted = false;
  final List<Map<String, dynamic>> entries = [];
  final List<Map<String, dynamic>> habits = [];
  final List<Map<String, dynamic>> logs = [];
  final List<Map<String, dynamic>> tickets = [];
  final List<String> requests = [];
  final List<Uri> urls = [];
  int _ids = 0;

  int nextId() => ++_ids;

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path.replaceFirst('/api/v1', '');
    final key = '${request.method} $path';
    requests.add(key);
    urls.add(request.url);
    final body = request.body.isEmpty ? <String, dynamic>{} : jsonDecode(request.body) as Map<String, dynamic>;

    switch (key) {
      case 'GET /users/pin/status':
        return _json(200, {'has_pin': pin != null});
      case 'POST /users/pin':
        pin = body['pin'] as String;
        return _json(200, {'message': 'PIN configurado correctamente.'});
      case 'POST /users/pin/verify':
        return _json(200, {'valid': pin != null && body['pin'] == pin});
      case 'DELETE /users/pin':
        pin = null;
        return _json(200, {'message': 'PIN eliminado correctamente.'});
      case 'GET /users/profile':
        return _json(200, profile);
      case 'PUT /users/profile':
        profile = {...profile, 'name': body['name'], 'occupation': body['occupation']};
        return _json(200, profile);
      case 'DELETE /users':
        accountDeleted = true;
        return http.Response('', 204);
      case 'GET /journal/entries':
        final q = request.url.queryParameters['q']?.toLowerCase();
        final result = entries.where((e) {
          if (q == null || q.isEmpty) return true;
          return '${e['title']} ${e['content']}'.toLowerCase().contains(q);
        }).toList();
        return _json(200, result);
      case 'GET /habits':
        return _json(200, habits);
      case 'POST /habits':
        final habit = {
          'id': nextId(),
          'name': body['name'],
          'category': body['category'],
          'frequency': body['frequency'],
          'streak': 0,
          'status': 'pending',
          'paused_by_ai': false,
        };
        habits.add(habit);
        return _json(200, habit);
      case 'GET /habit-logs':
        return _json(200, logs);
      case 'POST /habit-logs':
        final log = {...body, 'id': nextId()};
        logs.add(log);
        return _json(200, log);
      case 'GET /analytics/dashboard':
        final from = request.url.queryParameters['from'];
        final to = request.url.queryParameters['to'];
        return _json(200, {
          'from': from,
          'to': to,
          'journal_entries': entries.length,
          'sentiments': {'positive': 2, 'neutral': 1, 'negative': 0},
          'top_categories': [
            {'category': 'Trabajo', 'count': 2}
          ],
          'habit_completions': logs.length,
          'active_habits': habits.length,
        });
      case 'GET /support/tickets':
        return _json(200, tickets.map((t) => {...t, 'messages': []}).toList());
      case 'POST /support/tickets':
        final ticket = {
          'id': nextId(),
          'subject': body['subject'],
          'category': body['category'] ?? 'general',
          'priority': 'normal',
          'status': 'open',
          'messages': [
            {'id': nextId(), 'author_id': 1, 'is_staff': false, 'body': body['message'] ?? ''}
          ],
        };
        tickets.add(ticket);
        return _json(201, ticket);
    }

    if (request.method == 'DELETE' && path.startsWith('/habit-logs/')) {
      logs.removeWhere((l) => '/habit-logs/${l['id']}' == path);
      return http.Response('', 204);
    }
    if (request.method == 'GET' && path.startsWith('/support/tickets/')) {
      final id = int.parse(path.split('/').last);
      return _json(200, tickets.firstWhere((t) => t['id'] == id));
    }
    if (request.method == 'POST' && path.startsWith('/support/tickets/') && path.endsWith('/messages')) {
      final id = int.parse(path.split('/')[3]);
      final ticket = tickets.firstWhere((t) => t['id'] == id);
      (ticket['messages'] as List).add({'id': nextId(), 'author_id': 1, 'is_staff': false, 'body': body['message']});
      return http.Response('', 204);
    }
    return _json(404, {'error': 'No simulado: $key'});
  }
}

ApiClient _clientFor(_Server server) =>
    ApiClient(client: MockClient(server.handle), tokenStorage: _Tokens(), timeout: const Duration(seconds: 5));

Map<String, dynamic> _entry(int id, String title, String content, String sentiment, DateTime date, {String category = 'Trabajo'}) => {
      'id': id,
      'date': _day(date),
      'title': title,
      'content': content,
      'sentiment': sentiment,
      'category': category,
    };

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 30));

class _NoFeedback implements SubmitAiFeedbackUseCase {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _NoStress implements RunStressCheckUseCase {
  @override
  dynamic noSuchMethod(Invocation invocation) async => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('US04 Bloqueo mediante PIN', () {
    test('configura el PIN, lo verifica al abrir la aplicación y lo desactiva', () async {
      final server = _Server();
      final api = PinApi(client: _clientFor(server));

      expect(await api.status(), isFalse, reason: 'sin PIN la aplicación no pide el bloqueo');

      await api.set('1234');
      expect(await api.status(), isTrue);
      expect(await api.verify('1234'), isTrue, reason: 'el PIN correcto abre la aplicación');
      expect(await api.verify('9999'), isFalse, reason: 'un PIN incorrecto no abre la aplicación');

      await api.remove();
      expect(await api.status(), isFalse);
    });
  });

  group('US05 Perfil de usuario', () {
    test('edita el nombre y la ocupación y quedan guardados en el servidor', () async {
      final server = _Server();
      final api = ProfileApi(client: _clientFor(server));
      final viewModel = ProfileViewModel(
        getProfile: GetProfileUseCase(api: api),
        updateProfile: UpdateProfileUseCase(api: api),
        deleteAccount: DeleteAccountUseCase(api: api),
      );
      await _settle();
      expect(viewModel.profile!.name, 'Ana');

      final saved = await viewModel.save(name: 'Ana María', occupation: 'Profesional joven');

      expect(saved, isTrue);
      expect(viewModel.saved, isTrue);
      expect(viewModel.profile!.name, 'Ana María');
      expect(server.profile['occupation'], 'Profesional joven');
    });
  });

  group('US07 Eliminación de cuenta', () {
    test('elimina la cuenta en el servidor y borra lo que queda en el teléfono', () async {
      final server = _Server();
      final api = ProfileApi(client: _clientFor(server));
      var localDataCleared = false;
      final viewModel = ProfileViewModel(
        getProfile: GetProfileUseCase(api: api),
        updateProfile: UpdateProfileUseCase(api: api),
        deleteAccount: DeleteAccountUseCase(api: api, onDeleted: () async => localDataCleared = true),
      );
      await _settle();

      final deleted = await viewModel.delete();

      expect(deleted, isTrue);
      expect(server.accountDeleted, isTrue);
      expect(localDataCleared, isTrue);
    });

    test('si el servidor falla, no se borra nada en el teléfono', () async {
      final api = ProfileApi(
          client: ApiClient(
              client: MockClient((request) async => request.method == 'DELETE'
                  ? _json(500, {'error': 'Error interno'})
                  : _json(200, {'id': 1, 'email': 'ana@example.com'})),
              tokenStorage: _Tokens(),
              timeout: const Duration(seconds: 5)));
      var localDataCleared = false;
      final viewModel = ProfileViewModel(
        getProfile: GetProfileUseCase(api: api),
        updateProfile: UpdateProfileUseCase(api: api),
        deleteAccount: DeleteAccountUseCase(api: api, onDeleted: () async => localDataCleared = true),
      );
      await _settle();

      final deleted = await viewModel.delete();

      expect(deleted, isFalse);
      expect(localDataCleared, isFalse);
      expect(viewModel.errorMessage, 'Error interno');
    });
  });

  group('US16 Búsqueda por palabras clave', () {
    test('la búsqueda envía el término y muestra solo las entradas que lo contienen', () async {
      final server = _Server()
        ..entries.addAll([
          _entry(1, 'Examen final', 'Estudié toda la noche', 'negative', DateTime(2026, 11, 20)),
          _entry(2, 'Paseo', 'Caminé por el parque', 'positive', DateTime(2026, 11, 21)),
        ]);
      final viewModel = JournalListViewModel(
        getEntries: GetJournalEntriesUseCase(
            repository: JournalRepositoryImpl(api: JournalApi(client: _clientFor(server)))),
      );
      await _settle();
      expect(viewModel.filteredEntries, hasLength(2));

      viewModel.onSearchChanged('examen');
      await Future<void>.delayed(const Duration(milliseconds: 600));

      expect(server.urls.last.queryParameters['q'], 'examen');
      expect(viewModel.filteredEntries.map((e) => e.title), ['Examen final']);
      viewModel.dispose();
    });

    test('combina la búsqueda con el filtro de sentimiento', () async {
      final server = _Server()
        ..entries.addAll([
          _entry(1, 'Examen final', 'Estudié', 'negative', DateTime(2026, 11, 20)),
          _entry(2, 'Examen oral', 'Salió bien', 'positive', DateTime(2026, 11, 21)),
        ]);
      final viewModel = JournalListViewModel(
        getEntries: GetJournalEntriesUseCase(
            repository: JournalRepositoryImpl(api: JournalApi(client: _clientFor(server)))),
      );
      await _settle();

      viewModel.onSearchChanged('examen');
      await Future<void>.delayed(const Duration(milliseconds: 600));
      viewModel.selectSentiment(1); // Positivo

      expect(viewModel.filteredEntries.map((e) => e.title), ['Examen oral']);
      viewModel.dispose();
    });
  });

  group('US17 Calendario de estado de ánimo', () {
    testWidgets('muestra las entradas del día seleccionado con su estado de ánimo', (tester) async {
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final today = DateTime.now();
      final entries = [
        JournalEntry.fromJson(_entry(1, 'Un buen día', 'Todo salió bien', 'positive', today)),
        JournalEntry.fromJson(_entry(2, 'Día pesado', 'Mucho trabajo', 'negative', today.subtract(const Duration(days: 1)))),
      ];

      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: JournalCalendarView(entries: entries)),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Un buen día'), findsWidgets, reason: 'hoy aparece seleccionado con su entrada');
      expect(find.textContaining('Positivo'), findsWidgets);
    });
  });

  group('US21 y US22 Hábitos', () {
    HabitsViewModel build(_Server server) {
      final repository = HabitsRepositoryImpl(api: HabitsApi(client: _clientFor(server)));
      return HabitsViewModel(
        getHabits: GetHabitsUseCase(repository: repository),
        getLogs: GetHabitLogsUseCase(repository: repository),
        createHabit: CreateHabitUseCase(repository: repository),
        deleteHabit: DeleteHabitUseCase(repository: repository),
        toggleToday: ToggleHabitTodayUseCase(repository: repository),
        submitAiFeedback: _NoFeedback(),
        runStressCheck: _NoStress(),
      );
    }

    test('US21: crea un hábito y aparece en la lista con su categoría y frecuencia', () async {
      final server = _Server();
      final viewModel = build(server);
      await _settle();

      final created = await viewModel.addHabit(name: 'Caminar 15 minutos', category: 'Salud física', frequency: 'Diario');

      expect(created, isTrue);
      expect(viewModel.habits.map((h) => h.name), ['Caminar 15 minutos']);
      expect(viewModel.habits.single.category, 'Salud física');
      expect(server.habits.single['frequency'], 'Daily', reason: 'la interfaz dice Diario y el servidor recibe Daily');
    });

    test('US22: marcar el hábito lo registra como cumplido hoy y volver a marcarlo lo desmarca', () async {
      final server = _Server();
      final viewModel = build(server);
      await _settle();
      await viewModel.addHabit(name: 'Meditar', category: 'Salud mental', frequency: 'Diario');
      final habit = viewModel.habits.single;
      expect(viewModel.doneTodayCount, 0);

      await viewModel.toggleHabit(habit);
      expect(viewModel.doneTodayCount, 1, reason: 'el cumplimiento de hoy queda registrado');
      expect(server.logs, hasLength(1));
      expect(server.logs.single['habit_id'], habit.id);

      await viewModel.toggleHabit(habit);
      expect(viewModel.doneTodayCount, 0, reason: 'desmarcar elimina el registro de hoy');
      expect(server.logs, isEmpty);
    });
  });

  group('US31 Dashboard de analítica', () {
    test('muestra las métricas del periodo que entrega el servidor y cambia entre semana y mes', () async {
      final now = DateTime.now();
      final server = _Server()
        ..entries.addAll([
          _entry(1, 'a', 'x', 'positive', now),
          _entry(2, 'b', 'y', 'positive', now),
          _entry(3, 'c', 'z', 'neutral', now),
        ]);
      final client = _clientFor(server);
      final analytics = AnalyticsApi(client: client);
      final habitsRepository = HabitsRepositoryImpl(api: HabitsApi(client: client));
      final viewModel = InsightsViewModel(
        analyticsApi: analytics,
        getDashboard: GetDashboardUseCase(api: analytics),
        getHabits: GetHabitsUseCase(repository: habitsRepository),
        exportReport: ExportReportUseCase(api: analytics),
      );
      await _settle();

      expect(viewModel.dashboard, isNotNull);
      expect(viewModel.dashboard!.journalEntries, 3);
      expect(viewModel.dashboard!.sentiments['positive'], 2);
      expect(viewModel.dashboard!.topCategories.single.category, 'Trabajo');

      final monthFrom = server.urls.lastWhere((u) => u.path.endsWith('/analytics/dashboard')).queryParameters['from']!;
      await viewModel.selectRange(0); // Semana
      final weekFrom = server.urls.lastWhere((u) => u.path.endsWith('/analytics/dashboard')).queryParameters['from']!;

      expect(DateTime.parse(weekFrom).isAfter(DateTime.parse(monthFrom)), isTrue,
          reason: 'la semana empieza después que el mes');
    });
  });

  group('US37 Soporte técnico', () {
    test('crea un ticket, aparece en Mis tickets y se puede responder en su conversación', () async {
      final server = _Server();
      final api = SupportApi(client: _clientFor(server));
      final support = SupportViewModel(getTickets: GetTicketsUseCase(api: api), createTicket: CreateTicketUseCase(api: api));
      await _settle();
      expect(support.tickets, isEmpty);

      final sent = await support.sendTicket('No puedo cambiar mi PIN');

      expect(sent, isTrue);
      expect(support.tickets.map((t) => t.subject), ['No puedo cambiar mi PIN']);
      expect(support.lastCreated!.status, 'open');

      final detail = TicketDetailViewModel(getTicket: GetTicketUseCase(api: api), sendMessage: SendTicketMessageUseCase(api: api));
      await detail.load(support.lastCreated!.id);
      expect(detail.ticket!.messages, hasLength(1));

      await detail.reply('Ya lo probé de nuevo y sigue igual');

      expect(detail.ticket!.messages, hasLength(2));
      expect(detail.ticket!.messages.last.body, 'Ya lo probé de nuevo y sigue igual');
      expect(detail.ticket!.messages.last.isStaff, isFalse);
    });

    test('un mensaje vacío no crea ningún ticket', () async {
      final server = _Server();
      final api = SupportApi(client: _clientFor(server));
      final support = SupportViewModel(getTickets: GetTicketsUseCase(api: api), createTicket: CreateTicketUseCase(api: api));
      await _settle();

      expect(await support.sendTicket('   '), isFalse);
      expect(server.requests, isNot(contains('POST /support/tickets')));
    });
  });
}
