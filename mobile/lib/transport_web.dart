import 'package:http/browser_client.dart';
import 'package:http/http.dart' as http;

/// The browser keeps the HttpOnly session cookie.
http.Client platformTransport() => BrowserClient()..withCredentials = true;

/// The web build talks to the origin that served it, unless CLINICS_API_BASE is set.
Uri? defaultOrigin() {
  const base = String.fromEnvironment('CLINICS_API_BASE');
  return base.isEmpty ? Uri.base.resolve('/') : Uri.parse(base).resolve('/');
}
