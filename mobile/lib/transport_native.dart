import 'package:http/http.dart' as http;

import 'cookie_client.dart';
import 'device_store_native.dart';

/// Android and other native builds keep the session cookie themselves.
http.Client platformTransport() => SessionCookieClient(http.Client(),
    kept: readRemembered, keep: writeRemembered);

/// Native builds reach the server set at build time with
/// --dart-define=CLINICS_API_BASE=https://host[:port]. Without it there is no origin.
Uri? defaultOrigin() {
  const base = String.fromEnvironment('CLINICS_API_BASE');
  return base.isEmpty ? null : Uri.parse(base).resolve('/');
}
