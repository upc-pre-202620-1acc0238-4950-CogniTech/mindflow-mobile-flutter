import '../../../core/network/api_exception.dart';
import '../domain/journal_entry.dart';
import '../domain/journal_repository.dart';
import 'journal_api.dart';
import 'offline_journal_store.dart';

/// Diario con soporte sin conexión: lo que se escribe sin red queda en una cola local y se
/// envía en la siguiente lectura con conexión; la lista usa la última copia guardada.
class JournalRepositoryImpl implements JournalRepository {
  static const _syncBatchSize = 10;

  final JournalApi api;
  final OfflineJournalStore? offline;
  JournalRepositoryImpl({required this.api, this.offline});

  Future<int>? _syncInFlight;

  @override
  Future<List<JournalEntry>> getRecentEntries({int limit = 3}) async {
    await syncPending();
    try {
      final remote = await api.getRecentEntries(limit: limit);
      return [...await _pendingEntries(), ...remote].take(limit).toList();
    } on ApiException catch (e) {
      if (!e.isOffline) rethrow;
      return (await _offlineEntries(e)).take(limit).toList();
    }
  }

  @override
  Future<List<JournalEntry>> getEntries({String? query}) async {
    await syncPending();
    final searching = query != null && query.trim().isNotEmpty;
    try {
      final remote = await api.getEntries(query: query);
      if (searching) return remote;
      await _cache(remote);
      return [...await _pendingEntries(), ...remote];
    } on ApiException catch (e) {
      if (!e.isOffline) rethrow;
      final local = await _offlineEntries(e);
      if (!searching) return local;
      final needle = query.trim().toLowerCase();
      return local
          .where((entry) => '${entry.title} ${entry.content}'.toLowerCase().contains(needle))
          .toList();
    }
  }

  @override
  Future<JournalEntry> getEntry(int id) => api.getEntry(id);

  @override
  Future<JournalEntry> createEntry({
    required String content,
    required String category,
    String sentiment = 'neutral',
    String title = '',
  }) async {
    try {
      return await api.createEntry(
          content: content, category: category, sentiment: sentiment, title: title);
    } on ApiException catch (e) {
      // Solo sin conexión. Con un timeout el servidor pudo haberla guardado y se duplicaría.
      if (e.statusCode != 0) rethrow;
      final store = offline;
      final owner = await store?.currentOwner();
      if (store == null || owner == null) rethrow;
      final now = DateTime.now();
      final pending = PendingEntry(
        clientId: OfflineJournalStore.newClientId(),
        owner: owner,
        date: JournalApi.isoDate(now),
        title: title,
        content: content,
        sentiment: sentiment,
        category: category,
        updatedAt: now,
      );
      await store.enqueue(pending);
      return pending.toEntry();
    }
  }

  /// Envía la cola. Devuelve cuántas entradas quedaron sincronizadas; si no hay red,
  /// las deja para el próximo intento sin interrumpir a quien llama.
  @override
  Future<int> syncPending() =>
      _syncInFlight ??= _sync().whenComplete(() => _syncInFlight = null);

  Future<int> _sync() async {
    final store = offline;
    if (store == null) return 0;
    var synced = 0;
    try {
      final owner = await store.currentOwner();
      if (owner == null) return 0;
      final pending = await store.pendingFor(owner);
      for (var i = 0; i < pending.length; i += _syncBatchSize) {
        final batch = pending.skip(i).take(_syncBatchSize).toList();
        final acknowledged = await api.syncEntries(batch.map((e) => e.toSyncJson()).toList());
        await store.remove(acknowledged);
        synced += acknowledged.length;
      }
    } catch (_) {
      // Se reintenta en la próxima lectura; el envío es idempotente por client_id.
    }
    return synced;
  }

  @override
  Future<void> discardPending(JournalEntry entry) async {
    final store = offline;
    final owner = await store?.currentOwner();
    if (store == null || owner == null) return;
    final matches = (await store.pendingFor(owner)).where((p) => p.toEntry().id == entry.id);
    await store.remove(matches.map((p) => p.clientId).toSet());
  }

  Future<List<JournalEntry>> _pendingEntries() async {
    try {
      final owner = await offline?.currentOwner();
      if (owner == null) return [];
      final pending = await offline!.pendingFor(owner);
      return pending.reversed.map((e) => e.toEntry()).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _cache(List<JournalEntry> entries) async {
    try {
      final owner = await offline?.currentOwner();
      if (owner != null) await offline!.cacheEntries(owner, entries);
    } catch (_) {
      // La copia local es un extra: si falla, la lista en línea se muestra igual.
    }
  }

  Future<List<JournalEntry>> _offlineEntries(ApiException cause) async {
    final owner = await offline?.currentOwner();
    if (owner == null) throw cause;
    final cached = await offline!.cachedEntries(owner);
    final pending = await _pendingEntries();
    if (cached == null && pending.isEmpty) throw cause;
    return [...pending, ...?cached];
  }

  @override
  Future<JournalEntry> updateEntry({
    required int id,
    required String title,
    required String content,
    required String sentiment,
    required String category,
  }) =>
      api.updateEntry(id: id, title: title, content: content, sentiment: sentiment, category: category);

  @override
  Future<void> deleteEntry(int id) => api.deleteEntry(id);
}
