import 'package:flutter_test/flutter_test.dart';
import 'package:mindflow_workday/core/storage/local_prefs.dart';
import 'package:mindflow_workday/features/insights/domain/ai_insights.dart';
import 'package:mindflow_workday/features/reminders/domain/reminder_settings.dart';
import 'package:mindflow_workday/features/reminders/domain/zone_resolver.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:mindflow_workday/features/reminders/infrastructure/reminder_scheduler.dart';
import 'package:mindflow_workday/features/reminders/presentation/reminders_view_model.dart';

class MemoryPrefs extends LocalPrefs {
  final Map<String, String> values = {};
  @override
  Future<String?> getString(String key) async => values[key];
  @override
  Future<void> setString(String key, String value) async => values[key] = value;
}

class FakeScheduler implements ReminderScheduler {
  bool grant = true;
  int permissionRequests = 0;
  List<DailyReminder> scheduled = [];

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return grant;
  }

  @override
  Future<void> replaceAll(List<DailyReminder> reminders) async => scheduled = reminders;

  @override
  Future<void> cancelAll() async => scheduled = [];
}

void main() {
  group('Horario de recordatorios', () {
    test('por defecto no programa nada', () {
      expect(buildReminderSchedule(const ReminderSettings()), isEmpty);
    });

    test('hidratación cada 3 horas entre 09:00 y 18:00', () {
      final schedule = buildReminderSchedule(const ReminderSettings(
          hydrationEnabled: true, hydrationEveryHours: 3, hydrationStartMinute: 540, hydrationEndMinute: 1080));

      expect(schedule.map((r) => formatMinuteOfDay(r.minuteOfDay)), ['09:00', '12:00', '15:00', '18:00']);
      expect(schedule.map((r) => r.id).toSet(), hasLength(4));
    });

    test('nunca pasa de medianoche y no choca con el id de hábitos', () {
      final schedule = buildReminderSchedule(const ReminderSettings(
          habitsEnabled: true,
          habitsMinute: 7 * 60 + 5,
          hydrationEnabled: true,
          hydrationEveryHours: 1,
          hydrationStartMinute: 0,
          hydrationEndMinute: 1439));

      expect(schedule, hasLength(25));
      expect(schedule.every((r) => r.minuteOfDay < 1440), isTrue);
      expect(schedule.map((r) => r.id).toSet(), hasLength(25));
      expect(schedule.first.minute, 5);
    });

    test('guarda y recupera los ajustes; lo dañado vuelve a los valores por defecto', () {
      const settings = ReminderSettings(habitsEnabled: true, habitsMinute: 480, hydrationEveryHours: 4);

      final decoded = ReminderSettings.decode(settings.encode());

      expect(decoded.habitsEnabled, isTrue);
      expect(decoded.habitsMinute, 480);
      expect(decoded.hydrationEveryHours, 4);
      expect(ReminderSettings.decode('{roto').anyEnabled, isFalse);
      expect(ReminderSettings.decode('{"habitsMinute":"texto"}').habitsMinute, 1200);
    });
  });

  group('Zona horaria de los recordatorios', () {
    setUpAll(tz_data.initializeTimeZones);
    bool exists(String name) => tz.timeZoneDatabase.locations.containsKey(name);

    test('usa la zona del teléfono, incluidos los alias como GMT', () {
      expect(resolveZoneName('America/Lima', const Duration(hours: -5), exists), 'America/Lima');
      expect(resolveZoneName('GMT', Duration.zero, exists), 'GMT');
    });

    test('una zona desconocida conserva la diferencia horaria real', () {
      for (final hours in [-8, -5, 0, 2, 9]) {
        final name = resolveZoneName('Zona/Rara', Duration(hours: hours), exists);
        final now = tz.TZDateTime.now(tz.getLocation(name));
        expect(now.timeZoneOffset, Duration(hours: hours), reason: name);
      }
    });
  });

  group('RemindersViewModel', () {
    test('al activar pide permiso, programa y guarda', () async {
      final prefs = MemoryPrefs();
      final scheduler = FakeScheduler();
      final vm = RemindersViewModel(prefs: prefs, scheduler: scheduler);
      await vm.load();

      await vm.update(vm.settings.copyWith(habitsEnabled: true));

      expect(scheduler.permissionRequests, 1);
      expect(scheduler.scheduled.single.id, habitReminderId);
      expect(ReminderSettings.decode(prefs.values[RemindersViewModel.storageKey]).habitsEnabled, isTrue);
    });

    test('sin permiso no finge que quedó activado', () async {
      final prefs = MemoryPrefs();
      final scheduler = FakeScheduler()..grant = false;
      final vm = RemindersViewModel(prefs: prefs, scheduler: scheduler);
      await vm.load();

      await vm.update(vm.settings.copyWith(hydrationEnabled: true));

      expect(vm.settings.hydrationEnabled, isFalse);
      expect(scheduler.scheduled, isEmpty);
      expect(prefs.values, isEmpty);
      expect(vm.errorMessage, isNotNull);
    });

    test('al apagar se cancela sin volver a pedir permiso', () async {
      final scheduler = FakeScheduler();
      final vm = RemindersViewModel(prefs: MemoryPrefs(), scheduler: scheduler);
      await vm.load();
      await vm.update(vm.settings.copyWith(habitsEnabled: true));

      await vm.update(vm.settings.copyWith(habitsEnabled: false));

      expect(scheduler.permissionRequests, 1);
      expect(scheduler.scheduled, isEmpty);
    });
  });

  group('Analíticas con IA', () {
    test('la letra crece con la frecuencia dentro de los límites', () {
      expect(wordFontSize(1, 1, 9), 14);
      expect(wordFontSize(9, 1, 9), 32);
      expect(wordFontSize(5, 1, 9), 23);
      expect(wordFontSize(3, 3, 3), 23);
    });

    test('lee el resumen aunque la IA no haya respondido', () {
      final weekly = WeeklySummary.fromJson({'journal_entries': 3, 'summary': null});

      expect(weekly.journalEntries, 3);
      expect(weekly.summary, isNull);
    });
  });
}
