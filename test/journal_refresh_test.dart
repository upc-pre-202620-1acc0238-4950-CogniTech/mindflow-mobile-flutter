import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindflow_workday/core/di/service_locator.dart';
import 'package:mindflow_workday/core/theme/app_colors.dart';
import 'package:mindflow_workday/features/journal/application/get_journal_entries_use_case.dart';
import 'package:mindflow_workday/features/journal/domain/journal_entry.dart';
import 'package:mindflow_workday/features/journal/domain/journal_repository.dart';
import 'package:mindflow_workday/features/journal/presentation/journal_list_page.dart';
import 'package:mindflow_workday/features/journal/presentation/journal_list_view_model.dart';

class FakeRepository implements JournalRepository {
  List<JournalEntry> entries = [];

  @override
  Future<List<JournalEntry>> getEntries({String? query}) async => entries;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final entry = JournalEntry(
  id: 1,
  date: DateTime(2026, 11, 28),
  title: 'Entrada creada desde Hoy',
  content: 'texto',
  sentiment: 'neutral',
  category: 'Reflexión personal',
);

void main() {
  late FakeRepository repository;
  late ValueNotifier<int> signal;

  setUp(() {
    repository = FakeRepository();
    signal = ValueNotifier(0);
    getIt.registerFactory<JournalListViewModel>(() =>
        JournalListViewModel(getEntries: GetJournalEntriesUseCase(repository: repository)));
  });

  tearDown(() => getIt.reset());

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(extensions: const [AppColorsTheme(AppColors.light)]),
      home: JournalListPage(refreshSignal: signal),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Aún no hay entradas.'), findsOneWidget);
  }

  testWidgets('al volver a la pestaña aparece lo creado desde otra', (tester) async {
    await pumpPage(tester);

    repository.entries = [entry];
    signal.value++;
    await tester.pumpAndSettle();

    expect(find.text('Entrada creada desde Hoy'), findsOneWidget);
  });

  testWidgets('la lista vacía se puede recargar deslizando hacia abajo', (tester) async {
    await pumpPage(tester);

    repository.entries = [entry];
    await tester.fling(find.text('Aún no hay entradas.'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect(find.text('Entrada creada desde Hoy'), findsOneWidget);
  });
}
