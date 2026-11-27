import 'package:flutter/material.dart';

import '../../../core/network/api_exception.dart';
import '../../ai_feedback/application/submit_ai_feedback_use_case.dart';
import '../application/delete_journal_entry_use_case.dart';
import '../application/get_journal_entry_use_case.dart';
import '../application/update_journal_entry_use_case.dart';
import '../domain/journal_entry.dart';
import '../infrastructure/journal_api.dart';

class EntryDetailViewModel extends ChangeNotifier {
  final GetJournalEntryUseCase getEntry;
  final UpdateJournalEntryUseCase updateEntry;
  final DeleteJournalEntryUseCase deleteEntry;
  final SubmitAiFeedbackUseCase submitAiFeedback;
  final JournalApi extrasApi;

  EntryDetailViewModel({
    required this.extrasApi,
    required this.getEntry,
    required this.updateEntry,
    required this.deleteEntry,
    required this.submitAiFeedback,
  });

  bool isLoading = true;
  bool isSaving = false;
  bool isDeleted = false;
  String? errorMessage;
  JournalEntry? entry;

  bool isUpdatingExtras = false;
  String? extrasError;
  List<EntryTag> userTags = [];

  /// Tipos y tamaño que admite el backend.
  static const allowedExtensions = [
    'jpg', 'jpeg', 'png', 'gif', 'webp', 'mp3', 'wav', 'ogg', 'mp4', 'webm', 'pdf'
  ];
  static const maxAttachmentBytes = 10 * 1024 * 1024 - 64 * 1024;
  static const allowedMimeTypes = [
    'image/jpeg', 'image/png', 'image/gif', 'image/webp', 'audio/mpeg', 'audio/wav',
    'audio/x-wav', 'audio/ogg', 'video/mp4', 'video/webm', 'application/pdf'
  ];

  void rejectTooLarge() {
    extrasError = 'El archivo supera el límite de 10 MB.';
    notifyListeners();
  }

  Future<void> loadUserTags() async {
    try {
      userTags = await extrasApi.getTags();
      notifyListeners();
    } on ApiException {
      // Las sugerencias son opcionales: se puede escribir una etiqueta nueva igual.
    }
  }

  Future<void> addTag(String name) => _changeExtras(() async {
        final tag = await extrasApi.createTag(name.trim());
        if (entry!.tags.any((t) => t.id == tag.id)) return;
        await extrasApi.addEntryTag(entryId: entry!.id, tagId: tag.id);
        entry = entry!.copyWith(tags: [...entry!.tags, tag]);
        if (!userTags.any((t) => t.id == tag.id)) userTags = [...userTags, tag];
      });

  Future<void> removeTag(EntryTag tag) => _changeExtras(() async {
        await extrasApi.removeEntryTag(entryId: entry!.id, tagId: tag.id);
        entry = entry!.copyWith(tags: entry!.tags.where((t) => t.id != tag.id).toList());
      });

  Future<void> attach(String filename, List<int> bytes) async {
    if (bytes.length > maxAttachmentBytes) return rejectTooLarge();
    await _changeExtras(() async {
      final media =
          await extrasApi.uploadMedia(entryId: entry!.id, filename: filename, bytes: bytes);
      entry = entry!.copyWith(media: [...entry!.media, media]);
    });
  }

  Future<void> removeMedia(EntryMedia media) => _changeExtras(() async {
        await extrasApi.deleteMedia(media.id);
        entry = entry!.copyWith(media: entry!.media.where((m) => m.id != media.id).toList());
      });

  Future<void> _changeExtras(Future<void> Function() action) async {
    if (entry == null || isUpdatingExtras) return;
    isUpdatingExtras = true;
    extrasError = null;
    notifyListeners();
    try {
      await action();
    } on ApiException catch (e) {
      extrasError = e.message;
    } finally {
      isUpdatingExtras = false;
      notifyListeners();
    }
  }

  bool isSubmittingAiRating = false;
  int? myAiRating;

  Future<void> load(int id) async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      entry = await getEntry.execute(id);
    } on ApiException catch (e) {
      errorMessage = e.message;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> save({
    required String title,
    required String content,
    required String sentiment,
    required String category,
  }) async {
    if (entry == null) return false;
    isSaving = true;
    notifyListeners();
    try {
      final previous = entry!;
      final updated = await updateEntry.execute(
        id: previous.id,
        title: title,
        content: content,
        // Si cambió el texto, que el estado de ánimo se vuelva a analizar.
        sentiment: content != previous.content ? 'auto' : sentiment,
        category: category,
      );
      // La respuesta de la actualización no incluye etiquetas ni adjuntos.
      entry = updated.copyWith(tags: previous.tags, media: previous.media);
      return true;
    } on ApiException catch (e) {
      errorMessage = e.message;
      return false;
    } finally {
      isSaving = false;
      notifyListeners();
    }
  }

  Future<bool> delete() async {
    if (entry == null) return false;
    isSaving = true;
    notifyListeners();
    try {
      await deleteEntry.execute(entry!.id);
      isDeleted = true;
      return true;
    } on ApiException catch (e) {
      errorMessage = e.message;
      return false;
    } finally {
      isSaving = false;
      notifyListeners();
    }
  }

  Future<void> rateAiResponse(int rating) async {
    if (entry == null) return;
    isSubmittingAiRating = true;
    notifyListeners();
    try {
      await submitAiFeedback.execute(
        contentId: entry!.id,
        contentType: 'journal',
        rating: rating,
      );
      myAiRating = rating;
    } catch (_) {
      errorMessage = 'No se pudo guardar tu calificación.';
    } finally {
      isSubmittingAiRating = false;
      notifyListeners();
    }
  }
}
