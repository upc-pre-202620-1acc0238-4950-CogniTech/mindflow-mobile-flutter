import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../domain/journal_entry.dart';
import 'entry_detail_view_model.dart';

/// Etiquetas y adjuntos de una entrada.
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

  Future<void> _attach(BuildContext context) async {
    // Android filtra por tipo MIME; el backend vuelve a validar la extensión.
    final file = await openFile(acceptedTypeGroups: const [
      XTypeGroup(
        label: 'Imagen, audio, video o PDF',
        extensions: EntryDetailViewModel.allowedExtensions,
        mimeTypes: EntryDetailViewModel.allowedMimeTypes,
      ),
    ]);
    if (file == null) return;
    // Se revisa el tamaño antes de cargar el archivo en memoria.
    if (await file.length() > EntryDetailViewModel.maxAttachmentBytes) {
      viewModel.rejectTooLarge();
      return;
    }
    await viewModel.attach(file.name, await file.readAsBytes());
  }

  Future<void> _removeMedia(BuildContext context, EntryMedia media) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Quitar el adjunto?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Quitar')),
        ],
      ),
    );
    if (confirmed == true) await viewModel.removeMedia(media);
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
        const SizedBox(height: 14),
        const Text('Adjuntos', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        for (final media in entry.media)
          _MediaTile(media: media, onRemove: busy ? null : () => _removeMedia(context, media)),
        OutlinedButton.icon(
          onPressed: busy ? null : () => _attach(context),
          icon: const Icon(Icons.attach_file),
          label: const Text('Adjuntar archivo'),
        ),
        Text('Imagen, audio, video o PDF de hasta 10 MB.',
            style: TextStyle(fontSize: 12, color: colors.textSecondary)),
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

class _MediaTile extends StatelessWidget {
  final EntryMedia media;
  final VoidCallback? onRemove;
  const _MediaTile({required this.media, required this.onRemove});

  static const _kinds = {
    'image': ('Imagen', Icons.image_outlined),
    'audio': ('Audio', Icons.audiotrack_outlined),
    'video': ('Video', Icons.videocam_outlined),
    'document': ('Documento', Icons.picture_as_pdf_outlined),
  };

  @override
  Widget build(BuildContext context) {
    final (label, icon) = _kinds[media.type] ?? ('Archivo', Icons.insert_drive_file_outlined);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: media.type == 'image'
          ? ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(
                media.url,
                width: 48,
                height: 48,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Icon(icon),
              ),
            )
          : Icon(icon),
      title: Text(label),
      subtitle: const Text('Toca para abrir'),
      onTap: () => launchUrl(Uri.parse(media.url), mode: LaunchMode.externalApplication),
      trailing: IconButton(
        tooltip: 'Quitar adjunto',
        icon: const Icon(Icons.delete_outline),
        onPressed: onRemove,
      ),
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
