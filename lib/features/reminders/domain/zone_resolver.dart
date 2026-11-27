/// Elige la zona horaria con la que programar los recordatorios. Si la del teléfono no se
/// conoce, usa una que tenga la misma diferencia con UTC, para no avisar a deshora.
String resolveZoneName(String? deviceZone, Duration offset, bool Function(String) exists) {
  if (deviceZone != null && exists(deviceZone)) return deviceZone;
  // Perú es el público objetivo: con UTC-5 se prefiere Lima.
  if (offset == const Duration(hours: -5)) return 'America/Lima';
  if (offset == Duration.zero) return 'UTC';
  if (offset.inMinutes % 60 == 0) {
    // En los nombres "Etc/GMT" el signo va invertido: UTC+2 es "Etc/GMT-2".
    final hours = offset.inHours;
    final name = 'Etc/GMT${hours > 0 ? '-' : '+'}${hours.abs()}';
    if (exists(name)) return name;
  }
  return 'UTC';
}
