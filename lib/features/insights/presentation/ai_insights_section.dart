import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../domain/ai_insights.dart';
import 'insights_view_model.dart';

/// Resumen semanal redactado por la IA y nube de palabras del periodo elegido.
class AiInsightsSection extends StatelessWidget {
  final InsightsViewModel viewModel;
  const AiInsightsSection({super.key, required this.viewModel});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: colors.tintBlue, borderRadius: BorderRadius.circular(16)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Tu semana según MindFlow AI',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              _summary(colors),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const Text('Palabras que más se repiten',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        _cloud(colors),
      ],
    );
  }

  Widget _summary(AppColors colors) {
    final weekly = viewModel.weeklySummary;
    if (weekly == null) {
      return Text(
        viewModel.isLoadingSummary ? 'Preparando tu resumen…' : 'No se pudo cargar tu resumen.',
        style: TextStyle(fontSize: 15, color: colors.textSecondary),
      );
    }
    final text = weekly.summary ??
        (weekly.journalEntries == 0
            ? 'Escribe en tu diario esta semana para recibir un resumen.'
            : 'La IA no está disponible en este momento. Vuelve a intentarlo más tarde.');
    return Text(text, style: const TextStyle(fontSize: 15, height: 1.5));
  }

  Widget _cloud(AppColors colors) {
    final words = viewModel.wordCloud;
    if (words == null) {
      return Text(
        viewModel.isLoadingWords ? 'Cargando…' : 'No se pudo cargar la nube de palabras.',
        style: TextStyle(fontSize: 14, color: colors.textSecondary),
      );
    }
    if (words.isEmpty) {
      return Text('Aún no hay suficientes palabras en este periodo.',
          style: TextStyle(fontSize: 14, color: colors.textSecondary));
    }
    final counts = words.map((w) => w.count).toList()..sort();
    // Orden alfabético para que las más frecuentes no queden todas juntas.
    final sorted = [...words]..sort((a, b) => a.word.compareTo(b.word));
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 4,
      children: [
        for (final word in sorted)
          Semantics(
            label: '${word.word}, ${word.count} veces',
            excludeSemantics: true,
            child: Text(
              word.word,
              style: TextStyle(
                fontSize: wordFontSize(word.count, counts.first, counts.last),
                fontWeight: word.count == counts.last ? FontWeight.w700 : FontWeight.w500,
                color: word.count == counts.last ? colors.primary : colors.text,
              ),
            ),
          ),
      ],
    );
  }
}
