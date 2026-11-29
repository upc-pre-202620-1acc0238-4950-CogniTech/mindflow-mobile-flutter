import 'package:flutter_test/flutter_test.dart';
import 'package:mindflow_workday/core/network/api_exception.dart';
import 'package:mindflow_workday/features/auth/application/google_auth_use_case.dart';
import 'package:mindflow_workday/features/auth/application/sign_in_use_case.dart';
import 'package:mindflow_workday/features/auth/domain/auth_repository.dart';
import 'package:mindflow_workday/features/auth/domain/auth_session.dart';
import 'package:mindflow_workday/features/auth/infrastructure/google_credential_provider.dart';
import 'package:mindflow_workday/features/auth/presentation/login_view_model.dart';

class FakeRepository implements AuthRepository {
  final List<String> credentials = [];
  ApiException? rejection;

  @override
  Future<AuthSession> googleAuth({required String credential}) async {
    credentials.add(credential);
    if (rejection != null) throw rejection!;
    return const AuthSession(id: 1, email: 'a@example.com', token: 'jwt');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeProvider implements GoogleCredentialProvider {
  String? token = 'id-token';
  ApiException? failure;
  int signOuts = 0;

  @override
  Future<String?> getIdToken() async {
    if (failure != null) throw failure!;
    return token;
  }

  @override
  Future<void> signOut() async => signOuts++;
}

void main() {
  late FakeRepository repository;
  late FakeProvider provider;
  late LoginViewModel viewModel;

  setUp(() {
    repository = FakeRepository();
    provider = FakeProvider();
    viewModel = LoginViewModel(
      signIn: SignInUseCase(repository: repository),
      googleAuth: GoogleAuthUseCase(repository: repository),
      googleCredentials: provider,
    );
  });

  test('envía al backend el token de Google y devuelve la sesión', () async {
    final session = await viewModel.submitGoogle();

    expect(session?.token, 'jwt');
    expect(repository.credentials, ['id-token']);
    expect(viewModel.isLoading, isFalse);
  });

  test('cancelar el selector no llama al backend ni muestra error', () async {
    provider.token = null;

    expect(await viewModel.submitGoogle(), isNull);
    expect(repository.credentials, isEmpty);
    expect(viewModel.errorMessage, isNull);
    expect(viewModel.isLoading, isFalse);
  });

  test('si el backend rechaza el token, lo explica y olvida la cuenta', () async {
    repository.rejection = const ApiException(401, 'Token de Google inválido o expirado.');

    expect(await viewModel.submitGoogle(), isNull);
    expect(viewModel.errorMessage, 'Token de Google inválido o expirado.');
    expect(provider.signOuts, 1);
  });

  test('un fallo de Google se muestra y deja la pantalla utilizable', () async {
    provider.failure = const ApiException(401, 'No se pudo iniciar sesión con Google.');

    expect(await viewModel.submitGoogle(), isNull);
    expect(viewModel.errorMessage, 'No se pudo iniciar sesión con Google.');
    expect(viewModel.isLoading, isFalse);
  });

  test('sin proveedor, el acceso con Google no está disponible', () {
    final withoutGoogle = LoginViewModel(
      signIn: SignInUseCase(repository: repository),
      googleAuth: GoogleAuthUseCase(repository: repository),
    );

    expect(withoutGoogle.isGoogleAvailable, isFalse);
  });
}
