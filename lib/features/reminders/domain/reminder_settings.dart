import 'dart:convert';

/// Horario de recordatorios elegido por el usuario. Se guarda solo en el
/// dispositivo; las notificaciones son locales (no requieren servidor).
class ReminderSettings {
  static const hydrationIntervals = [1, 2, 3, 4];

  final bool habitsEnabled;

  /// Hora del recordatorio de hábitos, en minutos desde la medianoche.
  final int habitsMinute;
  final bool hydrationEnabled;
  final int hydrationEveryHours;
  final int hydrationStartMinute;
  final int hydrationEndMinute;

  const ReminderSettings({
    this.habitsEnabled = false,
    this.habitsMinute = 20 * 60,
    this.hydrationEnabled = false,
    this.hydrationEveryHours = 2,
    this.hydrationStartMinute = 9 * 60,
    this.hydrationEndMinute = 19 * 60,
  });

  bool get anyEnabled => habitsEnabled || hydrationEnabled;

  ReminderSettings copyWith({
    bool? habitsEnabled,
    int? habitsMinute,
    bool? hydrationEnabled,
    int? hydrationEveryHours,
    int? hydrationStartMinute,
    int? hydrationEndMinute,
  }) =>
      ReminderSettings(
        habitsEnabled: habitsEnabled ?? this.habitsEnabled,
        habitsMinute: habitsMinute ?? this.habitsMinute,
        hydrationEnabled: hydrationEnabled ?? this.hydrationEnabled,
        hydrationEveryHours: hydrationEveryHours ?? this.hydrationEveryHours,
        hydrationStartMinute: hydrationStartMinute ?? this.hydrationStartMinute,
        hydrationEndMinute: hydrationEndMinute ?? this.hydrationEndMinute,
      );

  String encode() => jsonEncode({
        'habitsEnabled': habitsEnabled,
        'habitsMinute': habitsMinute,
        'hydrationEnabled': hydrationEnabled,
        'hydrationEveryHours': hydrationEveryHours,
        'hydrationStartMinute': hydrationStartMinute,
        'hydrationEndMinute': hydrationEndMinute,
      });

  /// Devuelve los valores por defecto si no hay nada guardado o está dañado.
  static ReminderSettings decode(String? raw) {
    const defaults = ReminderSettings();
    if (raw == null) return defaults;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return ReminderSettings(
        habitsEnabled: json['habitsEnabled'] as bool? ?? defaults.habitsEnabled,
        habitsMinute: json['habitsMinute'] as int? ?? defaults.habitsMinute,
        hydrationEnabled: json['hydrationEnabled'] as bool? ?? defaults.hydrationEnabled,
        hydrationEveryHours: json['hydrationEveryHours'] as int? ?? defaults.hydrationEveryHours,
        hydrationStartMinute: json['hydrationStartMinute'] as int? ?? defaults.hydrationStartMinute,
        hydrationEndMinute: json['hydrationEndMinute'] as int? ?? defaults.hydrationEndMinute,
      );
    } on FormatException {
      return defaults;
    } on TypeError {
      return defaults;
    }
  }
}

/// Una notificación que se repite todos los días a la misma hora.
class DailyReminder {
  final int id;
  final int minuteOfDay;
  final String title;
  final String body;

  const DailyReminder({
    required this.id,
    required this.minuteOfDay,
    required this.title,
    required this.body,
  });

  int get hour => minuteOfDay ~/ 60;
  int get minute => minuteOfDay % 60;
}

const habitReminderId = 100;
const hydrationReminderBaseId = 200;

/// Traduce los ajustes a la lista de notificaciones diarias a programar.
List<DailyReminder> buildReminderSchedule(ReminderSettings settings) {
  final reminders = <DailyReminder>[];
  if (settings.habitsEnabled) {
    reminders.add(DailyReminder(
      id: habitReminderId,
      minuteOfDay: settings.habitsMinute,
      title: 'Tus hábitos de hoy',
      body: 'Tómate un momento para revisar y marcar tus hábitos.',
    ));
  }
  if (settings.hydrationEnabled) {
    final step = settings.hydrationEveryHours.clamp(1, 12) * 60;
    var id = hydrationReminderBaseId;
    for (var minute = settings.hydrationStartMinute;
        minute <= settings.hydrationEndMinute && minute < 24 * 60;
        minute += step) {
      reminders.add(DailyReminder(
        id: id++,
        minuteOfDay: minute,
        title: 'Hora de hidratarte',
        body: 'Un vaso de agua también es cuidarte.',
      ));
    }
  }
  return reminders;
}

String formatMinuteOfDay(int minuteOfDay) =>
    '${(minuteOfDay ~/ 60).toString().padLeft(2, '0')}:${(minuteOfDay % 60).toString().padLeft(2, '0')}';
