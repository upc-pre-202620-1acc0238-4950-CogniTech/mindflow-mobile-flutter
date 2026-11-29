import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../domain/journal_entry.dart';
import 'entry_detail_view_model.dart';

/// Etiquetas de una entrada.
class EntryExtrasSection extends StatelessWidget {
  final EntryDetailViewModel viewModel;
  const EntryExtrasSection({super.key, required this.viewModel});

  Future<void> _addTag(BuildContext context) async {
    await viewModel.loadUserTags();
    if (!context.mounted) return;
    final used = viewModel.entry!.tags.map((t) => t.id).toSet();
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _TagDialog(
        suggestions: viewModel.userTags.where((t) => !used.contains(t.id)).toList(),
      ),
    );
    if (name != null && name.trim().isNotEmpty) await viewModel.addTag(name);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final entry = viewModel.entry!;
    final busy = viewModel.isUpdatingExtras;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Etiquetas', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final tag in entry.tags)
              InputChip(label: Text(tag.name), onDeleted: busy ? null : () => viewModel.removeTag(tag)),
            ActionChip(
              avatar: const Icon(Icons.add, size: 18),
              label: const Text('Añadir'),
              onPressed: busy ? null : () => _addTag(context),
            ),
          ],
        ),
        if (busy) const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator()),
        if (viewModel.extrasError != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(viewModel.extrasError!, style: TextStyle(color: colors.crisisText)),
          ),
      ],
    );
  }
}

class _TagDialog extends StatefulWidget {
  final List<EntryTag> suggestions;
  const _TagDialog({required this.suggestions});

  @override
  State<_TagDialog> createState() => _TagDialogState();
}

class _TagDialogState extends State<_TagDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Añadir etiqueta'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _controller,
              autofocus: true,
              maxLength: 50,
              decoration: const InputDecoration(hintText: 'Por ejemplo: exámenes'),
              onSubmitted: (value) => Navigator.of(context).pop(value),
            ),
            if (widget.suggestions.isNotEmpty)
              Wrap(
                spacing: 8,
                children: [
                  for (final tag in widget.suggestions.take(12))
                    ActionChip(label: Text(tag.name), onPressed: () => Navigator.of(context).pop(tag.name)),
                ],
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
        TextButton(
            onPressed: () => Navigator.of(context).pop(_controller.text), child: const Text('Añadir')),
      ],
    );
  }
}
