import 'package:flutter/material.dart';

import '../../features/auth/presentation/pin_lock_page.dart';
import '../../features/chat/presentation/chat_page.dart';
import '../../features/settings/infrastructure/pin_api.dart';
import '../../features/settings/infrastructure/pin_status_cache.dart';
import '../di/service_locator.dart';
import '../../features/habits/presentation/habits_page.dart';
import '../../features/insights/presentation/insights_page.dart';
import '../../features/journal/domain/journal_repository.dart';
import '../../features/journal/presentation/journal_list_page.dart';
import '../../features/settings/presentation/settings_page.dart';
import '../../features/today/presentation/today_page.dart';
import '../theme/app_colors.dart';

/// Bottom navigation shell: Today, Journal, Habits, Insights, Settings,
/// plus the floating "Talk" button for the AI chat (W2) from any inner
/// screen. All five tabs are wired to the real backend.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  /// How long the app can stay in the background before the PIN is asked again.
  static const relockAfter = Duration(seconds: 30);

  int _index = 0;
  DateTime? _backgroundedAt;
  bool _relocking = false;
  /// Las pestañas se mantienen vivas en el IndexedStack: se les avisa al volver a ellas
  /// para que muestren lo creado o cambiado desde otra.
  final _todayRefresh = ValueNotifier<int>(0);
  final _journalRefresh = ValueNotifier<int>(0);
  final _insightsRefresh = ValueNotifier<int>(0);

  late final List<Widget> _pages = [
    TodayPage(refreshSignal: _todayRefresh),
    JournalListPage(refreshSignal: _journalRefresh),
    const HabitsPage(),
    InsightsPage(refreshSignal: _insightsRefresh),
    const SettingsPage(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _rememberPinStatus();
  }

  /// Tras iniciar sesión no se pasa por el arranque: aquí se guarda el estado del PIN
  /// que permite abrir la app sin conexión.
  Future<void> _rememberPinStatus() async {
    if (!getIt.isRegistered<PinApi>()) return;
    try {
      await PinStatusCache.save(await getIt<PinApi>().status());
    } catch (_) {
      // Sin red: se queda el último valor conocido.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _todayRefresh.dispose();
    _journalRefresh.dispose();
    _insightsRefresh.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _backgroundedAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final since = _backgroundedAt;
      _backgroundedAt = null;
      _syncOfflineEntries();
      if (since != null && DateTime.now().difference(since) >= relockAfter) _relockIfPinSet();
    }
  }

  void _syncOfflineEntries() {
    if (getIt.isRegistered<JournalRepository>()) getIt<JournalRepository>().syncPending();
  }

  Future<void> _relockIfPinSet() async {
    if (_relocking) return;
    _relocking = true;
    try {
      final hasPin = await getIt<PinApi>().status();
      if (!hasPin || !mounted) return;
      await Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(builder: (_) => const PopScope(canPop: false, child: PinLockPage(overlay: true))),
      );
    } catch (_) {
      // Offline or expired token: nothing to lock against; the next API call
      // handles a 401 on its own.
    } finally {
      _relocking = false;
    }
  }

  void _onTab(int i) {
    setState(() => _index = i);
    final signal = {0: _todayRefresh, 1: _journalRefresh, 3: _insightsRefresh}[i];
    if (signal != null) signal.value++;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      body: IndexedStack(index: _index, children: _pages),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChatPage())),
        backgroundColor: colors.primary,
        icon: const Icon(Icons.chat_bubble_outline, color: Colors.white),
        label: const Text('Hablar', style: TextStyle(color: Colors.white)),
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: _index,
        onTap: _onTab,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.today_outlined), label: 'Hoy'),
          BottomNavigationBarItem(icon: Icon(Icons.menu_book_outlined), label: 'Diario'),
          BottomNavigationBarItem(icon: Icon(Icons.check_circle_outline), label: 'Hábitos'),
          BottomNavigationBarItem(icon: Icon(Icons.insights_outlined), label: 'Análisis'),
          BottomNavigationBarItem(icon: Icon(Icons.settings_outlined), label: 'Ajustes'),
        ],
      ),
    );
  }
}
