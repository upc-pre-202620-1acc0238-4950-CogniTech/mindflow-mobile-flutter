import '../../../core/network/api_client.dart';
import '../domain/ai_insights.dart';
import '../domain/analytics_dashboard.dart';

class AnalyticsApi {
  final ApiClient client;
  AnalyticsApi({required this.client});

  Future<AnalyticsDashboard> getDashboard({required DateTime from, required DateTime to}) async {
    final json = await client.get('/analytics/dashboard', query: {
      'from': _isoDate(from),
      'to': _isoDate(to),
    });
    return AnalyticsDashboard.fromJson(json as Map<String, dynamic>);
  }

  Future<WeeklySummary> getWeeklySummary() async {
    final json = await client.get('/analytics/weekly-summary') as Map<String, dynamic>;
    return WeeklySummary.fromJson(json);
  }

  Future<List<WordCount>> getWordCloud({required DateTime from, required DateTime to}) async {
    final json = await client.get('/analytics/word-cloud', query: {
      'from': _isoDate(from),
      'to': _isoDate(to),
    }) as Map<String, dynamic>;
    return ((json['words'] as List?) ?? [])
        .map((e) => WordCount.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<int>> downloadCsv() => client.getBytes('/analytics/report.csv');

  Future<List<int>> downloadPdf() => client.getBytes('/analytics/report.pdf');

  String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
