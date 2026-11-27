class EntryTag {
  final int id;
  final String name;
  const EntryTag({required this.id, required this.name});

  factory EntryTag.fromJson(Map<String, dynamic> json) =>
      EntryTag(id: json['id'] as int, name: (json['name'] as String?) ?? '');

  Map<String, dynamic> toJson() => {'id': id, 'name': name};
}

class EntryMedia {
  final int id;

  /// 'image', 'audio', 'video' o 'document', según lo clasifica el backend.
  final String type;
  final String url;
  const EntryMedia({required this.id, required this.type, required this.url});

  factory EntryMedia.fromJson(Map<String, dynamic> json) => EntryMedia(
        id: json['id'] as int,
        type: (json['type'] as String?) ?? 'file',
        url: (json['url'] as String?) ?? '',
      );

  Map<String, dynamic> toJson() => {'id': id, 'type': type, 'url': url};
}

class JournalEntry {
  final int id;
  final DateTime date;
  final String title;
  final String content;
  final String sentiment;
  final String category;
  final String? aiResponse;
  final List<EntryTag> tags;
  final List<EntryMedia> media;

  /// True mientras la entrada solo existe en el teléfono (escrita sin conexión).
  final bool isPending;

  const JournalEntry({
    required this.id,
    required this.date,
    required this.title,
    required this.content,
    required this.sentiment,
    required this.category,
    this.aiResponse,
    this.tags = const [],
    this.media = const [],
    this.isPending = false,
  });

  factory JournalEntry.fromJson(Map<String, dynamic> json) => JournalEntry(
        id: json['id'] as int,
        date: DateTime.parse(json['date'] as String),
        title: (json['title'] as String?) ?? '',
        content: (json['content'] as String?) ?? '',
        sentiment: (json['sentiment'] as String?) ?? 'neutral',
        category: (json['category'] as String?) ?? '',
        aiResponse: json['ai_response'] as String?,
        tags: ((json['tags'] as List?) ?? [])
            .map((e) => EntryTag.fromJson(e as Map<String, dynamic>))
            .toList(),
        media: ((json['media'] as List?) ?? [])
            .map((e) => EntryMedia.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date.toIso8601String().substring(0, 10),
        'title': title,
        'content': content,
        'sentiment': sentiment,
        'category': category,
        'ai_response': aiResponse,
        'tags': tags.map((t) => t.toJson()).toList(),
        'media': media.map((m) => m.toJson()).toList(),
      };

  JournalEntry copyWith({List<EntryTag>? tags, List<EntryMedia>? media}) => JournalEntry(
        id: id,
        date: date,
        title: title,
        content: content,
        sentiment: sentiment,
        category: category,
        aiResponse: aiResponse,
        tags: tags ?? this.tags,
        media: media ?? this.media,
        isPending: isPending,
      );
}

/// The backend always returns sentiment as English ('positive' / 'neutral' /
/// 'negative'); this maps it to the label shown in the UI.
String sentimentLabelEs(String sentiment) {
  switch (sentiment.toLowerCase()) {
    case 'positive':
      return 'Positivo';
    case 'negative':
      return 'Negativo';
    case 'auto':
      return 'Por analizar';
    default:
      return 'Neutral';
  }
}

extension JournalEntrySentimentLabel on JournalEntry {
  String get sentimentLabel => sentimentLabelEs(sentiment);
}
