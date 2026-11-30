import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/network/api_exception.dart';
import '../../habits/application/get_habits_use_case.dart';
import '../../habits/domain/habit.dart';
import '../application/export_report_use_case.dart';
import '../application/get_dashboard_use_case.dart';
import '../domain/ai_insights.dart';
import '../domain/analytics_dashboard.dart';
import '../infrastructure/analytics_api.dart';

class InsightsViewModel extends ChangeNotifier {
  final GetDashboardUseCase getDashboard;
  final GetHabitsUseCase getHabits;
  final ExportReportUseCase exportReport;

  /// Null en las pruebas que no lo necesitan: la sección de IA queda sin datos.
  final AnalyticsApi? analyticsApi;

  InsightsViewModel({
    this.analyticsApi,
    required this.getDashboard,
    required this.getHabits,
    required this.exportReport,
  }) {
    refresh();
  }

  static const ranges = ['Semana', 'Mes'];

  bool isLoading = true;
  bool isExporting = false;

  /// True when the last export was refused because the account is Freemium.
  bool requiresPremium = false;
  String? errorMessage;
  int rangeIndex = 1;
  AnalyticsDashboard? dashboard;
  WeeklySummary? weeklySummary;
  List<WordCount>? wordCloud;
  bool isLoadingSummary = false;
  bool isLoadingWords = false;
  bool _disposed = false;
  int bestStreak = 0;

  DateTime _rangeStart(DateTime now) => now.subtract(Duration(days: rangeIndex == 0 ? 7 : 30));

  /// Se cargan aparte: la IA puede tardar o fallar sin frenar el resto de la pantalla.
  Future<void> _loadSummary() async {
    final api = analyticsApi;
    if (api == null || isLoadingSummary) return;
    isLoadingSummary = true;
    _notify();
    try {
      weeklySummary = await api.getWeeklySummary();
    } catch (_) {
      // Se conserva el último resumen, si lo había.
    } finally {
      isLoadingSummary = false;
      _notify();
    }
  }

  Future<void> _loadWords() async {
    final api = analyticsApi;
    if (api == null) return;
    isLoadingWords = true;
    _notify();
    final requestedRange = rangeIndex;
    try {
      final now = DateTime.now();
      final words = await api.getWordCloud(from: _rangeStart(now), to: now);
      if (requestedRange == rangeIndex) wordCloud = words;
    } catch (_) {
      if (requestedRange == rangeIndex) wordCloud = null;
    } finally {
      if (requestedRange == rangeIndex) isLoadingWords = false;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> refresh() async {
    unawaited(_loadSummary());
    unawaited(_loadWords());
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      final now = DateTime.now();
      final from = _rangeStart(now);
      final results = await Future.wait([
        getDashboard.execute(from: from, to: now),
        getHabits.execute(),
      ]);
      dashboard = results[0] as AnalyticsDashboard;
      final habits = results[1] as List<Habit>;
      bestStreak =
          habits.isEmpty ? 0 : habits.map((h) => h.streak).reduce((a, b) => a > b ? a : b);
    } catch (_) {
      errorMessage = 'No se pudo cargar tu análisis. Desliza hacia abajo para reintentar.';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> selectRange(int index) async {
    rangeIndex = index;
    await refresh();
  }

  Future<String?> export({required bool pdf}) async {
    isExporting = true;
    requiresPremium = false;
    errorMessage = null;
    notifyListeners();
    try {
      final file = pdf ? await exportReport.executePdf() : await exportReport.executeCsv();
      return file.path;
    } on ApiException catch (e) {
      if (e.statusCode == 403) {
        requiresPremium = true;
      } else {
        errorMessage = 'No se pudo exportar el reporte. Intenta de nuevo.';
      }
      return null;
    } catch (_) {
      errorMessage = 'No se pudo exportar el reporte. Intenta de nuevo.';
      return null;
    } finally {
      isExporting = false;
      notifyListeners();
    }
  }
}
