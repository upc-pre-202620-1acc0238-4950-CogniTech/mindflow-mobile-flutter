import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/network/api_exception.dart';

abstract class GoogleCredentialProvider {
  /// ID token de Google para el backend, o null si la persona cerró el selector de cuentas.
  Future<String?> getIdToken();

  /// Olvida la cuenta elegida, para que la próxima vez vuelva a preguntar.
  Future<void> signOut();
}

class GoogleSignInCredentialProvider implements GoogleCredentialProvider {
  /// Client ID del cliente OAuth "Aplicación web" (es público). El backend valida que el
  /// token se haya emitido para este ID (`Google__ClientId`). Los clientes de Android no se
  /// referencian aquí: Google los reconoce por el paquete y la huella SHA-1.
  static const serverClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue: '733370385170-o6s558h3e3gh2h8igulsd17n7472edvs.apps.googleusercontent.com',
  );

  Future<void>? _initialization;

  Future<void> _ensureInitialized() => _initialization ??=
      GoogleSignIn.instance.initialize(serverClientId: serverClientId).onError((error, stack) {
        _initialization = null;
        Error.throwWithStackTrace(error!, stack);
      });

  @override
  Future<String?> getIdToken() async {
    try {
      await _ensureInitialized();
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw const ApiException(401, 'Google no devolvió un token de acceso.');
      }
      return idToken;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      throw ApiException(
          401, 'No se pudo iniciar sesión con Google (${e.code.name}). Usa tu correo o intenta más tarde.');
    }
  }

  @override
  Future<void> signOut() async {
    await _ensureInitialized();
    await GoogleSignIn.instance.signOut();
  }
}
