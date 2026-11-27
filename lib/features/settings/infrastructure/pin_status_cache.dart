import 'package:get_it/get_it.dart';

import '../../../core/storage/local_prefs.dart';

/// Último estado conocido del bloqueo con PIN, para decidir el arranque sin conexión.
/// Es un extra: si el almacenamiento falla, el arranque se comporta como sin dato.
abstract final class PinStatusCache {
  static const _key = 'pin_enabled';

  static LocalPrefs? get _prefs =>
      GetIt.instance.isRegistered<LocalPrefs>() ? GetIt.instance<LocalPrefs>() : null;

  static Future<void> save(bool enabled) async {
    try {
      await _prefs?.setBool(_key, enabled);
    } catch (_) {}
  }

  /// null si nunca se supo (o se borró al cerrar sesión). Solo los valores exactos
  /// cuentan: así un valor borrado nunca se interpreta como "sin PIN".
  static Future<bool?> read() async {
    try {
      return switch (await _prefs?.getString(_key)) { 'true' => true, 'false' => false, _ => null };
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear() async {
    try {
      await _prefs?.setString(_key, '');
    } catch (_) {}
  }
}
