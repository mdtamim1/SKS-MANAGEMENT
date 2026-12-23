import 'package:web/web.dart' as web;

const _key = 'sks_theme_mode';

String? readSavedThemeMode() {
  try {
    return web.window.localStorage.getItem(_key);
  } catch (_) {
    return null;
  }
}

void saveThemeMode(String mode) {
  try {
    web.window.localStorage.setItem(_key, mode);
  } catch (_) {}
}
