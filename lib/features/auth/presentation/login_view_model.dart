import 'package:flutter/material.dart';

import '../../../core/network/api_exception.dart';
import '../application/google_auth_use_case.dart';
import '../application/sign_in_use_case.dart';
import '../domain/auth_session.dart';
import '../infrastructure/google_credential_provider.dart';

class LoginViewModel extends ChangeNotifier {
  final SignInUseCase signIn;
  final GoogleAuthUseCase googleAuth;

  /// Null cuando no hay acceso con Google (por ejemplo, en pruebas): se oculta el botón.
  final GoogleCredentialProvider? googleCredentials;

  LoginViewModel({required this.signIn, required this.googleAuth, this.googleCredentials});

  bool get isGoogleAvailable => googleCredentials != null;

  bool isLoading = false;
  bool obscurePassword = true;
  String? errorMessage;

  void toggleObscurePassword() {
    obscurePassword = !obscurePassword;
    notifyListeners();
  }

  Future<AuthSession?> submit({required String email, required String password}) async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      final session = await signIn.execute(email: email, password: password);
      return session;
    } on ApiException catch (e) {
      errorMessage = e.message;
      return null;
    } catch (_) {
      errorMessage = 'No se pudo conectar. Revisa tu conexión e intenta de nuevo.';
      return null;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Abre el selector de cuentas y entra con la elegida. Devuelve null si se cancela.
  Future<AuthSession?> submitGoogle() async {
    final provider = googleCredentials;
    if (provider == null || isLoading) return null;
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      final credential = await provider.getIdToken();
      if (credential == null) return null;
      try {
        return await googleAuth.execute(credential: credential);
      } catch (_) {
        // Si el servidor la rechaza, la próxima vez se puede elegir otra cuenta.
        await provider.signOut().catchError((_) {});
        rethrow;
      }
    } on ApiException catch (e) {
      errorMessage = e.message;
      return null;
    } catch (_) {
      errorMessage = 'No se pudo conectar. Revisa tu conexión e intenta de nuevo.';
      return null;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }
}
