import '../infrastructure/profile_api.dart';

class DeleteAccountUseCase {
  final ProfileApi api;
  /// Borra lo que quede en el teléfono; se llama con la sesión todavía abierta.
  final Future<void> Function()? onDeleted;
  DeleteAccountUseCase({required this.api, this.onDeleted});

  Future<void> execute() async {
    await api.deleteAccount();
    await onDeleted?.call();
  }
}
