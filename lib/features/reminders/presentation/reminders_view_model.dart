import 'package:flutter/foundation.dart';

import '../../../core/storage/local_prefs.dart';
import '../domain/reminder_settings.dart';
import '../infrastructure/reminder_scheduler.dart';

class RemindersViewModel extends ChangeNotifier {
  static const storageKey = 'reminder_settings';

  final LocalPrefs prefs;
  final ReminderScheduler scheduler;

  RemindersViewModel({required this.prefs, required this.scheduler});

  ReminderSettings settings = const ReminderSettings();
  bool isLoading = true;
  bool isSaving = false;
  String? errorMessage;

  Future<void> load() async {
    try {
      settings = ReminderSettings.decode(await prefs.getString(storageKey));
    } catch (_) {
      errorMessage = 'No se pudieron leer tus recordatorios.';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Guarda y reprograma. Si se está activando algo y no hay permiso de
  /// notificaciones, no cambia nada y explica por qué.
  Future<void> update(ReminderSettings next) async {
    if (isSaving) return;
    isSaving = true;
    errorMessage = null;
    notifyListeners();
    try {
      final activating = (next.habitsEnabled && !settings.habitsEnabled) ||
          (next.hydrationEnabled && !settings.hydrationEnabled);
      if (activating && !await scheduler.requestPermission()) {
        errorMessage = 'Activa las notificaciones de MindFlow en los ajustes del teléfono para recibir recordatorios.';
        return;
      }
      await scheduler.replaceAll(buildReminderSchedule(next));
      await prefs.setString(storageKey, next.encode());
      settings = next;
    } catch (_) {
      errorMessage = 'No se pudo programar el recordatorio. Intenta de nuevo.';
    } finally {
      isSaving = false;
      notifyListeners();
    }
  }
}
