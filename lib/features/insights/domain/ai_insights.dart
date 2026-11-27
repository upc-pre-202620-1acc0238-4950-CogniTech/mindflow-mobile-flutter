/// Respuesta de `GET /analytics/weekly-summary`.
class WeeklySummary {
  final int journalEntries;

  /// Null si no hay entradas o la IA no está disponible.
  final String? summary;
  const WeeklySummary({required this.journalEntries, this.summary});

  factory WeeklySummary.fromJson(Map<String, dynamic> json) => WeeklySummary(
        journalEntries: (json['journal_entries'] as num?)?.toInt() ?? 0,
        summary: json['summary'] as String?,
      );
}

/// Un término de la nube de palabras (`GET /analytics/word-cloud`).
class WordCount {
  final String word;
  final int count;
  const WordCount(this.word, this.count);

  factory WordCount.fromJson(Map<String, dynamic> json) =>
      WordCount((json['word'] as String?) ?? '', (json['count'] as num?)?.toInt() ?? 0);
}

/// Tamaño de letra proporcional a la frecuencia, entre [min] y [max].
double wordFontSize(int count, int lowest, int highest, {double min = 14, double max = 32}) {
  if (highest <= lowest) return (min + max) / 2;
  return min + (max - min) * (count - lowest) / (highest - lowest);
}
