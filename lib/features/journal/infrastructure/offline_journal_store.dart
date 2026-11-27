import 'dart:convert';
import 'dart:math';

import '../../../core/storage/local_prefs.dart';
import '../../../core/storage/token_storage.dart';
import '../domain/journal_entry.dart';

/// Entrada escrita sin conexión, a la espera de enviarse con `POST /journal/entries/sync`.
class PendingEntry {
  /// Identificador generado en el teléfono: hace que reintentar el envío no duplique la entrada.
  final String clientId;

  /// Usuario que la escribió; nunca se envía con la sesión de otra cuenta.
  final String owner;
  final String date;
  final String title;
  final String content;
  final String sentiment;
  final String category;
  final DateTime updatedAt;

  const PendingEntry({
    required this.clientId,
    required this.owner,
    required this.date,
    required this.title,
    required this.content,
    required this.sentiment,
    required this.category,
    required this.updatedAt,
  });

  factory PendingEntry.fromJson(Map<String, dynamic> json) => PendingEntry(
        clientId: json['clientId'] as String,
        owner: json['owner'] as String,
        date: json['date'] as String,
        title: json['title'] as String,
        content: json['content'] as String,
        sentiment: json['sentiment'] as String,
        category: json['category'] as String,
        updatedAt: DateTime.parse(json['updatedAt'] as String),
      );

  Map<String, dynamic> toJson() => {
        'clientId': clientId,
        'owner': owner,
        'date': date,
        'title': title,
        'content': content,
        'sentiment': sentiment,
        'category': category,
        'updatedAt': updatedAt.toUtc().toIso8601String(),
      };

  Map<String, dynamic> toSyncJson() => {
        'client_id': clientId,
        'date': date,
        'title': title,
        'content': content,
        'sentiment': sentiment,
        'category': category,
        'client_updated_at': updatedAt.toUtc().toIso8601String(),
        'deleted': false,
      };

  /// Los ids negativos distinguen a las entradas locales de las del servidor.
  JournalEntry toEntry() => JournalEntry(
        id: -(clientId.hashCode.abs() + 1),
        date: DateTime.parse(date),
        title: title,
        content: content,
        sentiment: sentiment,
        category: category,
        isPending: true,
      );
}

/// Cola de envíos pendientes y última copia del diario, en almacenamiento cifrado.
class OfflineJournalStore {
  static const _queueKey = 'journal_pending';
  static const _cacheKey = 'journal_cache';
  static const maxCachedEntries = 50;

  final LocalPrefs prefs;
  final TokenStorage tokenStorage;
  OfflineJournalStore({required this.prefs, required this.tokenStorage});

  /// Id del usuario con sesión, leído del JWT guardado (funciona sin conexión).
  Future<String?> currentOwner() async => ownerFromToken(await tokenStorage.read());

  static String? ownerFromToken(String? token) {
    final parts = token?.split('.');
    if (parts == null || parts.length != 3) return null;
    try {
      final payload = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))));
      return (payload as Map<String, dynamic>)['user_id']?.toString();
    } catch (_) {
      return null;
    }
  }

  static String newClientId() {
    final random = Random.secure();
    return List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  Future<List<PendingEntry>> _readQueue() async {
    final raw = await prefs.getString(_queueKey);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => PendingEntry.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _writeQueue(List<PendingEntry> queue) =>
      prefs.setString(_queueKey, jsonEncode(queue.map((e) => e.toJson()).toList()));

  /// Las modificaciones se encadenan para que dos escrituras no se pisen.
  Future<void> _lock = Future.value();

  Future<T> _synchronized<T>(Future<T> Function() action) {
    final result = _lock.then((_) => action());
    _lock = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<List<PendingEntry>> pendingFor(String owner) async =>
      (await _readQueue()).where((e) => e.owner == owner).toList();

  Future<void> enqueue(PendingEntry entry) =>
      _synchronized(() async => _writeQueue([...await _readQueue(), entry]));

  Future<void> remove(Set<String> clientIds) => _synchronized(() async =>
      _writeQueue((await _readQueue()).where((e) => !clientIds.contains(e.clientId)).toList()));

  Future<void> removeAllFor(String owner) => _synchronized(() async {
        await _writeQueue((await _readQueue()).where((e) => e.owner != owner).toList());
        await clearCache();
      });

  Future<void> cacheEntries(String owner, List<JournalEntry> entries) => prefs.setString(
      _cacheKey,
      jsonEncode({
        'owner': owner,
        'entries': entries.take(maxCachedEntries).map((e) => e.toJson()).toList(),
      }));

  Future<List<JournalEntry>?> cachedEntries(String owner) async {
    final raw = await prefs.getString(_cacheKey);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      if (json['owner'] != owner) return null;
      return (json['entries'] as List)
          .map((e) => JournalEntry.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> clearCache() => prefs.setString(_cacheKey, '');
}
