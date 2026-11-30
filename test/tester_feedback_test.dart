// Pruebas de las correcciones que salieron de probar la aplicación en un celular:
// check-in que se reinicia, pausas legibles en modo oscuro y sugerencias de IA al día con los hábitos.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindflow_workday/core/theme/app_colors.dart';
import 'package:mindflow_workday/core/theme/app_theme.dart';
import 'package:mindflow_workday/features/habits/application/get_habit_suggestions_use_case.dart';
import 'package:mindflow_workday/features/habits/application/create_habit_use_case.dart';
import 'package:mindflow_workday/features/habits/domain/habit.dart';
import 'package:mindflow_workday/features/habits/domain/habit_suggestion.dart';
import 'package:mindflow_workday/features/habits/domain/habits_repository.dart';
import 'package:mindflow_workday/features/habits/domain/habit_log.dart';
import 'package:mindflow_workday/features/habits/presentation/habit_suggestions_view_model.dart';
import 'package:mindflow_workday/features/journal/application/create_journal_entry_use_case.dart';
import 'package:mindflow_workday/features/journal/domain/journal_entry.dart';
import 'package:mindflow_workday/features/pause/presentation/breathing_pause_page.dart';
import 'package:mindflow_workday/features/pause/presentation/micro_meditation_page.dart';
import 'package:mindflow_workday/features/profile/domain/user_profile.dart';
import 'package:mindflow_workday/features/today/application/load_today_use_case.dart';
import 'package:mindflow_workday/features/today/presentation/today_view_model.dart';
import 'package:mindflow_workday/features/wellness/domain/wellness_exercise.dart';

class _FakeLoadToday implements LoadTodayUseCase {
  @override
  Future<TodaySnapshot> execute() async => const TodaySnapshot(
        profile: UserProfile(id: 1, email: 'ana@example.com', name: 'Ana'),
        habits: [],
        recentEntries: [],
        exercises: [],
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _FakeCreateEntry implements CreateJournalEntryUseCase {
  bool fail = false;
  final List<String> sentiments = [];

  @override
  Future<JournalEntry> execute({
    required String content,
    required String category,
    String sentiment = 'neutral',
    String title = '',
  }) async {
    if (fail) throw Exception('sin red');
    sentiments.add(sentiment);
    return JournalEntry.fromJson({
      'id': 7,
      'date': '2026-11-30',
      'title': title,
      'content': content,
      'sentiment': sentiment,
      'category': category,
      'ai_response': 'Gracias por contarlo.',
    });
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _SuggestionsRepository implements HabitsRepository {
  @override
  Future<List<HabitSuggestion>> getSuggestions() async => const [
        HabitSuggestion(name: 'Caminar 10 minutos', category: 'Salud física', frequency: 'Daily', reason: 'Baja el estrés'),
        HabitSuggestion(name: 'Respirar antes de dormir', category: 'Sueño', frequency: 'Daily', reason: 'Ayuda a dormir'),
      ];

  @override
  Future<Habit> createHabit({required String name, required String category, required String frequency}) =>
      throw UnimplementedError();
  @override
  Future<List<Habit>> getHabits() => throw UnimplementedError();
  @override
  Future<List<HabitLog>> getLogs() => throw UnimplementedError();
  @override
  Future<void> deleteHabit(int id) => throw UnimplementedError();
  @override
  Future<void> toggleToday(Habit habit, {HabitLog? existingTodayLog}) => throw UnimplementedError();
}

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Check-in de Hoy', () {
    test('tocar de nuevo el estado elegido lo deselecciona', () async {
      final viewModel = TodayViewModel(loadToday: _FakeLoadToday(), createEntry: _FakeCreateEntry());
      await _settle();

      viewModel.pickMood(1);
      expect(viewModel.selectedMood, 1);
      viewModel.pickMood(1);
      expect(viewModel.selectedMood, isNull);
    });

    test('al guardar, las opciones se reinician y se conserva la respuesta de la IA', () async {
      final create = _FakeCreateEntry();
      final viewModel = TodayViewModel(loadToday: _FakeLoadToday(), createEntry: create);
      await _settle();
      viewModel.pickMood(0);

      await viewModel.saveCheckIn();

      expect(create.sentiments, hasLength(1));
      expect(viewModel.selectedMood, isNull, reason: 'el check-in quedó guardado: nada sigue marcado');
      expect(viewModel.checkInResult?.aiResponse, 'Gracias por contarlo.');
      expect(viewModel.isCheckingIn, isFalse);
    });

    test('elegir un estado nuevo empieza otro check-in y borra la respuesta anterior', () async {
      final viewModel = TodayViewModel(loadToday: _FakeLoadToday(), createEntry: _FakeCreateEntry());
      await _settle();
      viewModel.pickMood(0);
      await viewModel.saveCheckIn();
      expect(viewModel.checkInResult, isNotNull);

      viewModel.pickMood(2);

      expect(viewModel.selectedMood, 2);
      expect(viewModel.checkInResult, isNull);
    });

    test('si guardar falla, el estado elegido se conserva para reintentar', () async {
      final create = _FakeCreateEntry()..fail = true;
      final viewModel = TodayViewModel(loadToday: _FakeLoadToday(), createEntry: create);
      await _settle();
      viewModel.pickMood(3);

      await viewModel.saveCheckIn();

      expect(viewModel.selectedMood, 3);
      expect(viewModel.errorMessage, isNotNull);
    });
  });

  group('Sugerencias de IA y hábitos', () {
    HabitSuggestionsViewModel build(List<String> Function() habitNames) {
      final repository = _SuggestionsRepository();
      return HabitSuggestionsViewModel(
        getSuggestions: GetHabitSuggestionsUseCase(repository: repository),
        createHabit: CreateHabitUseCase(repository: repository),
      )..currentHabitNames = habitNames;
    }

    test('una sugerencia que ya es un hábito aparece como agregada y vuelve a «Agregar» al eliminarlo', () async {
      var habits = <String>['Caminar 10 minutos'];
      final viewModel = build(() => habits);
      await viewModel.refresh();
      expect(viewModel.addedIndexes, {0});

      habits = <String>[]; // el usuario elimina el hábito
      viewModel.syncAdded();

      expect(viewModel.addedIndexes, isEmpty);
    });

    test('al agregar un hábito vuelve a marcarse sin importar mayúsculas ni espacios', () async {
      var habits = <String>[];
      final viewModel = build(() => habits);
      await viewModel.refresh();
      expect(viewModel.addedIndexes, isEmpty);

      habits = <String>['  respirar ANTES de dormir '];
      viewModel.syncAdded();

      expect(viewModel.addedIndexes, {1});
    });

    test('sincronizar sin cambios no avisa a la interfaz', () async {
      final viewModel = build(() => ['Caminar 10 minutos']);
      await viewModel.refresh();
      var notified = 0;
      viewModel.addListener(() => notified++);

      viewModel.syncAdded();

      expect(notified, 0);
    });
  });

  group('Pausas rápidas en modo oscuro', () {
    const meditation = WellnessExercise(
      id: 1,
      type: 'meditation',
      name: 'Meditación para dormir',
      description: 'Suelta el día y deja que tu cuerpo descanse.',
      durationSeconds: 60,
    );
    const breathing = WellnessExercise(
      id: 2,
      type: 'breathing',
      name: 'Respiración cuadrada',
      description: 'Inhala, mantén, exhala y mantén durante cuatro tiempos.',
      durationSeconds: 60,
      inhaleSeconds: 4,
      holdSeconds: 4,
      exhaleSeconds: 4,
      holdAfterExhaleSeconds: 4,
      cycles: 3,
    );

    Color? colorOf(WidgetTester tester, String text) =>
        tester.widget<Text>(find.text(text)).style?.color;

    testWidgets('la descripción de la meditación usa el color de texto del tema oscuro', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: const MicroMeditationPage(exercise: meditation),
      ));
      await tester.pump();

      expect(colorOf(tester, meditation.description), AppColors.dark.text);
      expect(colorOf(tester, meditation.name), AppColors.dark.text);

      await tester.pumpWidget(const SizedBox()); // libera los temporizadores
    });

    testWidgets('la respiración muestra su descripción, legible en modo oscuro', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: const BreathingPausePage(exercise: breathing),
      ));
      await tester.pump();

      expect(find.text(breathing.description), findsOneWidget);
      expect(colorOf(tester, breathing.description), AppColors.dark.text);

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('en modo claro conserva el texto oscuro', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: const MicroMeditationPage(exercise: meditation),
      ));
      await tester.pump();

      expect(colorOf(tester, meditation.description), AppColors.light.text);

      await tester.pumpWidget(const SizedBox());
    });
  });
}
