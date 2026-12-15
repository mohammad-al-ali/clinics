import 'package:web/web.dart' as web;

const _key = 'clinics.appearance';

/// The look saved in this browser, or null. Private windows may refuse storage.
Future<String?> readAppearance() async {
  try {
    return web.window.localStorage.getItem(_key);
  } catch (_) {
    return null;
  }
}

Future<void> writeAppearance(String text) async {
  try {
    web.window.localStorage.setItem(_key, text);
  } catch (_) {
    // The choice still applies until the page closes.
  }
}
