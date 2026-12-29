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

// The web build sends no build or install headers, so these exist only to keep both stores the same shape.
const _installKey = 'clinics.install';

Future<String?> readInstallId() async {
  try {
    return web.window.localStorage.getItem(_installKey);
  } catch (_) {
    return null;
  }
}

Future<void> writeInstallId(String id) async {
  try {
    web.window.localStorage.setItem(_installKey, id);
  } catch (_) {
    // Private windows may refuse storage; the id then lasts for this page only.
  }
}

// The browser keeps the cookie that remembers the device itself, out of the page's reach (D106).
const _lockKey = 'clinics.lock';

Future<String?> readLock() async {
  try {
    return web.window.localStorage.getItem(_lockKey);
  } catch (_) {
    return null;
  }
}

Future<void> writeLock(String text) async {
  try {
    web.window.localStorage.setItem(_lockKey, text);
  } catch (_) {
    // Private windows may refuse storage; the choice then lasts for this page only.
  }
}
