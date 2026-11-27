import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mindflow_workday/core/network/api_client.dart';
import 'package:mindflow_workday/core/network/api_exception.dart';
import 'package:mindflow_workday/core/storage/local_prefs.dart';
import 'package:mindflow_workday/core/storage/token_storage.dart';
import 'package:mindflow_workday/features/journal/infrastructure/journal_api.dart';
import 'package:mindflow_workday/features/journal/infrastructure/journal_repository_impl.dart';
import 'package:mindflow_workday/features/journal/infrastructure/offline_journal_store.dart';
import 'package:mindflow_workday/features/settings/infrastructure/pin_status_cache.dart';

class MemoryPrefs extends LocalPrefs {
  final Map<String, String> values = {};

  @override
  Future<String?> getString(String key) async => values[key];
  @override
  Future<void> setString(String key, String value) async => values[key] = value;
  @override
  Future<bool?> getBool(String key) async => values[key] == null ? null : values[key] == 'true';
  @override
  Future<void> setBool(String key, bool value) async => values[key] = '$value';
}

String tokenFor(int userId) =>
    'h.${base64Url.encode(utf8.encode(jsonEncode({'user_id': '$userId'}))).replaceAll('=', '')}.s';

class FakeToken extends TokenStorage {
  String? token;
  FakeToken(this.token);
  @override
  Future<String?> read() async => token;
  @override
  Future<void> save(String value) async => token = value;
  @override
  Future<void> clear() async => token = null;
}

/// Backend de mentira con interruptor de red; la sincronización es idempotente por client_id.
class FakeServer {
  bool online = true;
  Duration delay = Duration.zero;
  final Map<String, Map<String, dynamic>> synced = {};
  final List<Map<String, dynamic>> entries = [];
  int syncCalls = 0;

  Future<http.Response> handle(http.Request request) async {
    if (!online) throw const SocketException('sin red');
    await Future<void>.delayed(delay);
    final path = request.url.path;
    if (path.endsWith('/journal/entries/sync')) {
      syncCalls++;
      final results = [];
      for (final item in (jsonDecode(request.body) as List).cast<Map<String, dynamic>>()) {
        final id = item['client_id'] as String;
        synced[id] = item;
        results.add({'client_id': id, 'action': 'created'});
      }
      return json(200, results);
    }
    if (request.method == 'POST') return json(200, entry(1, 'en línea'));
    return json(200, entries);
  }

  static http.Response json(int status, Object body) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

  static Map<String, dynamic> entry(int id, String content) => {
        'id': id,
        'date': '2026-11-27',
        'title': '',
        'content': content,
        'sentiment': 'neutral',
        'category': 'Trabajo',
      };
}

void main() {
  late FakeServer server;
  late FakeToken token;
  late MemoryPrefs prefs;
  late OfflineJournalStore store;
  late JournalRepositoryImpl repository;

  setUp(() {
    server = FakeServer();
    token = FakeToken(tokenFor(7));
    prefs = MemoryPrefs();
    store = OfflineJournalStore(prefs: prefs, tokenStorage: token);
    final client = ApiClient(
        client: MockClient(server.handle), tokenStorage: token, timeout: const Duration(milliseconds: 200));
    repository = JournalRepositoryImpl(api: JournalApi(client: client), offline: store);
  });

  Future<void> writeOffline(String content) async {
    server.online = false;
    await repository.createEntry(content: content, category: 'Trabajo', sentiment: 'auto');
  }

  test('lee el id de usuario del JWT y tolera tokens inválidos', () {
    expect(OfflineJournalStore.ownerFromToken(tokenFor(42)), '42');
    expect(OfflineJournalStore.ownerFromToken(null), isNull);
    expect(OfflineJournalStore.ownerFromToken('no-es-un-jwt'), isNull);
    expect(OfflineJournalStore.ownerFromToken('a.%%%.c'), isNull);
  });

  test('sin conexión la entrada queda en cola y aparece como pendiente', () async {
    server.online = false;

    final entry = await repository.createEntry(content: 'sin red', category: 'Trabajo', sentiment: 'auto');
    final list = await repository.getEntries();

    expect(entry.isPending, isTrue);
    expect(entry.id, isNegative);
    expect(list.single.content, 'sin red');
    expect(await store.pendingFor('7'), hasLength(1));
  });

  test('al volver la red se envía una sola vez y la cola se vacía', () async {
    await writeOffline('uno');
    await writeOffline('dos');
    server.online = true;

    await Future.wait([repository.syncPending(), repository.syncPending(), repository.getEntries()]);

    expect(server.synced.values.map((e) => e['content']).toSet(), {'uno', 'dos'});
    expect(server.syncCalls, 1);
    expect(server.synced.values.first['sentiment'], 'auto');
    expect(await store.pendingFor('7'), isEmpty);
  });

  test('si el envío falla, la entrada no se pierde', () async {
    await writeOffline('importante');

    expect(await repository.syncPending(), 0);
    expect(await store.pendingFor('7'), hasLength(1));
  });

  test('con timeout no se encola: el servidor pudo haberla guardado', () async {
    server.delay = const Duration(seconds: 1);

    await expectLater(
      repository.createEntry(content: 'lenta', category: 'Trabajo'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 408)),
    );
    expect(await store.pendingFor('7'), isEmpty);
  });

  test('lo escrito por un usuario no se envía con la sesión de otro', () async {
    await writeOffline('privado del usuario 7');
    token.token = tokenFor(8);
    server.online = true;

    final list = await repository.getEntries();

    expect(server.synced, isEmpty);
    expect(list.where((e) => e.isPending), isEmpty);
    expect(await store.pendingFor('7'), hasLength(1));
  });

  test('sin conexión muestra la última copia, y nunca la de otro usuario', () async {
    server.entries.add(FakeServer.entry(5, 'guardada en el servidor'));
    await repository.getEntries();
    server.online = false;

    expect((await repository.getEntries()).single.content, 'guardada en el servidor');
    expect(await repository.getEntries(query: 'inexistente'), isEmpty);

    token.token = tokenFor(8);
    await expectLater(repository.getEntries(), throwsA(isA<ApiException>()));
  });

  test('descartar quita solo esa entrada pendiente', () async {
    await writeOffline('a');
    await writeOffline('b');
    final pending = await repository.getEntries();

    await repository.discardPending(pending.firstWhere((e) => e.content == 'a'));

    expect((await store.pendingFor('7')).single.content, 'b');
  });

  test('eliminar la cuenta borra su cola y la copia local', () async {
    await writeOffline('a');

    await store.removeAllFor('7');

    expect(await store.pendingFor('7'), isEmpty);
    expect(await store.cachedEntries('7'), isNull);
  });

  group('PinStatusCache', () {
    setUp(() async {
      await GetIt.instance.reset();
      GetIt.instance.registerSingleton<LocalPrefs>(prefs);
    });
    tearDown(() => GetIt.instance.reset());

    test('un valor borrado es "desconocido", no "sin PIN"', () async {
      expect(await PinStatusCache.read(), isNull);
      await PinStatusCache.save(false);
      expect(await PinStatusCache.read(), isFalse);

      await PinStatusCache.clear();

      expect(await PinStatusCache.read(), isNull);
    });
  });
}
