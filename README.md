# MindFlow — app móvil (Flutter)

Cliente móvil de MindFlow (CogniTech · UPC, curso 1ACC0238). Consume el backend
`mindflow-backend` (ASP.NET Core). La plataforma probada es **Android**.

La app necesita conexión. Sin red permite escribir entradas del diario (se envían al reconectar) y
consultar la última lista descargada.

## Requisitos

| Herramienta | Versión |
|---|---|
| Flutter (canal estable) | **3.47.9**, la misma que usa la compilación automática. Mínimo 3.47 con Dart 3.13.7 |
| JDK | 17 (compilación automática). El que incluye Android Studio también ha funcionado (25, en Windows) |
| SDK de Android | Plataforma **API 37** y *Command-line Tools* |
| Gradle, Android Gradle Plugin, Kotlin | Los define el proyecto y se descargan solos (9.3.1, 9.1.0 y 2.4.0) |

Si tu máquina tiene versiones anteriores, **actualiza las herramientas**; no bajes las del proyecto.

## Preparar el entorno (Windows o macOS)

1. Instala Git y el [SDK de Flutter](https://docs.flutter.dev/get-started/install), y agrega
   `flutter/bin` al `PATH`.
2. Instala **Android Studio**, aunque programes en otro editor: es la forma más sencilla de obtener el
   SDK y el emulador. En *SDK Manager → SDK Tools*, marca **Android SDK Command-line Tools**.
3. Crea un emulador en **Device Manager** (por ejemplo, un Pixel). En una Mac con chip Apple elige una
   imagen **ARM64**.
4. Acepta las licencias y revisa el entorno:

   ```bash
   flutter doctor --android-licenses
   flutter doctor -v
   ```

   Para ejecutar en Android puedes ignorar los avisos de Xcode.

### Visual Studio Code

Instala la extensión **Flutter** (de Dart Code); agrega también **Dart**. La extensión no reemplaza al
SDK de Flutter. Abre la carpeta que contiene `pubspec.yaml`, elige el dispositivo en la **barra
inferior** y presiona **F5**.

## Ejecutar

Clona el repositorio en cualquier carpeta (se recomienda una ruta sin espacios ni tildes) y, desde la
carpeta que contiene `pubspec.yaml`:

```bash
flutter pub get                          # siempre antes de la primera ejecución
flutter emulators                        # lista los emuladores
flutter emulators --launch ID_DEL_EMULADOR
flutter run                              # usa el backend desplegado en Railway
```

Para apuntar a un backend local desde el emulador de Android (`10.0.2.2` es el `localhost` del equipo):

```bash
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:5080/api/v1
```

`android/local.properties`, `gradlew` y el wrapper de Gradle no están en el repositorio: Flutter los
genera en cada máquina. No los copies de otra computadora.

## Inicio de sesión con Google

Google solo permite el acceso si el **paquete** (`pe.edu.upc.mindflow_workday`) y el **SHA-1** de la
clave con la que se firmó la app están registrados como cliente OAuth de tipo *Android*.

Cada computadora tiene su propia clave *debug*. Para usar Google desde una máquina nueva:

1. Obtén su SHA-1, después de haber ejecutado la app una vez:

   ```bash
   cd android
   ./gradlew signingReport        # en Windows: .\gradlew.bat signingReport
   ```

   Si el comando no encuentra Java, define `JAVA_HOME` con el JDK de Android Studio.
2. En Google Cloud Console, en el mismo proyecto que el cliente web, crea otro cliente de tipo
   **Android** con ese paquete y ese SHA-1. No hay que cambiar código.

El ID del cliente web es público y viene por defecto en
`lib/features/auth/infrastructure/google_credential_provider.dart` (se puede cambiar con
`--dart-define=GOOGLE_SERVER_CLIENT_ID=...`). El backend debe tener ese mismo valor en
`Google__ClientId`. El resto de la app funciona con correo y contraseña sin configurar nada.

## Problemas comunes

| Síntoma | Qué hacer |
|---|---|
| No se reconocen los paquetes o los `import` | Ejecuta `flutter pub get` |
| `flutter.sdk not set in local.properties` | Ejecuta `flutter pub get` o `flutter run` antes de abrir `android/` en un IDE |
| `version solving failed` | Revisa `flutter --version` y actualiza Flutter |
| La compilación se queda sin memoria | `android/gradle.properties` permite hasta 8 GB (`-Xmx8G`); en equipos de 8 GB prueba un valor menor |
| Falta una plataforma de Android o una licencia | Instálala desde *SDK Manager* y ejecuta `flutter doctor --android-licenses` |

Si continúa, revisa `flutter doctor -v` y el **primer** error de la salida.

## iOS

La carpeta `ios/` es la base generada por Flutter y **no se ha probado ni terminado de configurar**:
falta, al menos, la configuración de Google para iOS. Usa un emulador de Android, también en macOS.

## Firma de release

Sin `android/key.properties` (no está en el repositorio), `flutter run --release` firma con la clave
*debug*. La compilación automática usa la clave guardada en los secretos de GitHub.

## Pruebas y análisis

```bash
flutter analyze
flutter test
```

## Estructura

`lib/features/<feature>/` separado en `application`, `domain`, `infrastructure` y `presentation`
(según lo que necesite cada una); DI con `get_it` (`lib/core/di/service_locator.dart`), cliente HTTP
en `lib/core/network/api_client.dart` (JWT en `flutter_secure_storage`, tiempos de espera y cierre de
sesión ante 401).

## Distribución

Cada push a `develop` compila el APK y lo envía con Firebase App Distribution
(`.github/workflows/firebase-distribute.yml`).
