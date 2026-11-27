import 'package:flutter/material.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/theme/app_colors.dart';
import '../domain/reminder_settings.dart';
import 'reminders_view_model.dart';

class RemindersPage extends StatefulWidget {
  const RemindersPage({super.key});

  @override
  State<RemindersPage> createState() => _RemindersPageState();
}

class _RemindersPageState extends State<RemindersPage> {
  late final RemindersViewModel _viewModel = getIt<RemindersViewModel>()..load();

  Future<int?> _pickTime(int minuteOfDay) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minuteOfDay ~/ 60, minute: minuteOfDay % 60),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    return picked == null ? null : picked.hour * 60 + picked.minute;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      appBar: AppBar(title: const Text('Recordatorios')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _viewModel,
          builder: (context, _) {
            if (_viewModel.isLoading) return const Center(child: CircularProgressIndicator());
            final settings = _viewModel.settings;
            final enabled = !_viewModel.isSaving;

            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                if (_viewModel.errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(_viewModel.errorMessage!, style: TextStyle(color: colors.crisisText)),
                  ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Mis hábitos'),
                  subtitle: const Text('Un aviso al día para revisarlos'),
                  value: settings.habitsEnabled,
                  onChanged: enabled ? (v) => _viewModel.update(settings.copyWith(habitsEnabled: v)) : null,
                ),
                if (settings.habitsEnabled)
                  _TimeRow(
                    label: 'Hora',
                    minuteOfDay: settings.habitsMinute,
                    onTap: enabled
                        ? () async {
                            final minute = await _pickTime(settings.habitsMinute);
                            if (minute != null) await _viewModel.update(settings.copyWith(habitsMinute: minute));
                          }
                        : null,
                  ),
                const Divider(height: 32),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Hidratación'),
                  subtitle: const Text('Recordatorios para tomar agua'),
                  value: settings.hydrationEnabled,
                  onChanged: enabled ? (v) => _viewModel.update(settings.copyWith(hydrationEnabled: v)) : null,
                ),
                if (settings.hydrationEnabled) ...[
                  const SizedBox(height: 4),
                  Text('Cada cuántas horas', style: TextStyle(fontSize: 13, color: colors.textSecondary)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final hours in ReminderSettings.hydrationIntervals)
                        ChoiceChip(
                          label: Text('$hours h'),
                          selected: settings.hydrationEveryHours == hours,
                          onSelected: enabled
                              ? (_) => _viewModel.update(settings.copyWith(hydrationEveryHours: hours))
                              : null,
                        ),
                    ],
                  ),
                  _TimeRow(
                    label: 'Desde',
                    minuteOfDay: settings.hydrationStartMinute,
                    onTap: enabled
                        ? () async {
                            final minute = await _pickTime(settings.hydrationStartMinute);
                            if (minute == null || minute > settings.hydrationEndMinute) return;
                            await _viewModel.update(settings.copyWith(hydrationStartMinute: minute));
                          }
                        : null,
                  ),
                  _TimeRow(
                    label: 'Hasta',
                    minuteOfDay: settings.hydrationEndMinute,
                    onTap: enabled
                        ? () async {
                            final minute = await _pickTime(settings.hydrationEndMinute);
                            if (minute == null || minute < settings.hydrationStartMinute) return;
                            await _viewModel.update(settings.copyWith(hydrationEndMinute: minute));
                          }
                        : null,
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  'Los avisos se programan en este teléfono. Android puede entregarlos con unos minutos '
                  'de diferencia para ahorrar batería.',
                  style: TextStyle(fontSize: 13, height: 1.4, color: colors.textSecondary),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _TimeRow extends StatelessWidget {
  final String label;
  final int minuteOfDay;
  final VoidCallback? onTap;
  const _TimeRow({required this.label, required this.minuteOfDay, required this.onTap});

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        trailing: Text(formatMinuteOfDay(minuteOfDay),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        onTap: onTap,
      );
}
