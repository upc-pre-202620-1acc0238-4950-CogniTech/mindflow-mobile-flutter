import '../../../core/network/api_client.dart';
import '../domain/journal_entry.dart';

class JournalApi {
  final ApiClient client;
  JournalApi({required this.client});

  Future<List<JournalEntry>> getRecentEntries({int limit = 3}) async {
    final json = await client.get('/journal/entries', query: {
      '_sort': 'date',
      '_order': 'desc',
      '_limit': limit,
    });
    return (json as List).map((e) => JournalEntry.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Full list for the Journal tab (List/Calendar). Category and sentiment
  /// are filtered client-side since the backend doesn't take those as
  /// query params; `q` runs a real server-side search over encrypted
  /// content via a hashed token index.
  Future<List<JournalEntry>> getEntries({String? query}) async {
    final json = await client.get('/journal/entries', query: {
      '_sort': 'date',
      '_order': 'desc',
      if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
    });
    return (json as List).map((e) => JournalEntry.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<JournalEntry> getEntry(int id) async {
    final json = await client.get('/journal/entries/$id');
    return JournalEntry.fromJson(json as Map<String, dynamic>);
  }

  Future<JournalEntry> updateEntry({
    required int id,
    required String title,
    required String content,
    required String sentiment,
    required String category,
  }) async {
    final json = await client.put('/journal/entries/$id', body: {
      'title': title,
      'content': content,
      'sentiment': sentiment,
      'category': category,
    });
    return JournalEntry.fromJson(json as Map<String, dynamic>);
  }

  Future<void> deleteEntry(int id) => client.delete('/journal/entries/$id');

  static String isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Devuelve los `client_id` que el servidor ya procesó.
  Future<Set<String>> syncEntries(List<Map<String, dynamic>> items) async {
    final json = await client.post('/journal/entries/sync', body: items);
    return (json as List).map((e) => (e as Map<String, dynamic>)['client_id'] as String).toSet();
  }

  Future<List<EntryTag>> getTags() async {
    final json = await client.get('/journal/tags');
    return (json as List).map((e) => EntryTag.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Si ya existe una etiqueta con ese nombre, el servidor devuelve la existente.
  Future<EntryTag> createTag(String name) async {
    final json = await client.post('/journal/tags', body: {'name': name});
    return EntryTag.fromJson(json as Map<String, dynamic>);
  }

  Future<void> addEntryTag({required int entryId, required int tagId}) =>
      client.post('/journal/entry-tags', body: {'entry_id': entryId, 'tag_id': tagId});

  Future<void> removeEntryTag({required int entryId, required int tagId}) async {
    final links = await client.get('/journal/entry-tags', query: {'entryId': entryId}) as List;
    for (final link in links.cast<Map<String, dynamic>>()) {
      if (link['tag_id'] == tagId) await client.delete('/journal/entry-tags/${link['id']}');
    }
  }

  Future<EntryMedia> uploadMedia({
    required int entryId,
    required String filename,
    required List<int> bytes,
  }) async {
    final json = await client.postFile('/journal/media/upload',
        fields: {'entryId': '$entryId'}, filename: filename, bytes: bytes);
    return EntryMedia.fromJson(json as Map<String, dynamic>);
  }

  Future<void> deleteMedia(int id) => client.delete('/journal/media/$id');

  Future<JournalEntry> createEntry({
    required String content,
    required String category,
    String sentiment = 'neutral',
    String title = '',
  }) async {
    final date = isoDate(DateTime.now());
    final json = await client.post('/journal/entries', body: {
      'date': date,
      'title': title,
      'content': content,
      'sentiment': sentiment,
      'category': category,
    });
    return JournalEntry.fromJson(json as Map<String, dynamic>);
  }
}
