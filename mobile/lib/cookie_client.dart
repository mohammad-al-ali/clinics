import 'dart:io' show IOException;

import 'package:http/http.dart' as http;

/// Keeps the session cookie for native builds, where no browser cookie jar exists.
///
/// Cookies live in memory only, so closing the app ends the session; the one that remembers the device (D106) is
/// also handed to [keep] and read back from [kept]. A Secure cookie is never sent over plain HTTP.
class SessionCookieClient extends http.BaseClient {
  SessionCookieClient(this._inner, {this.kept, this.keep});

  static const remembered = 'clinics_remember';

  final Future<String?> Function()? kept;
  final Future<void> Function(String? value)? keep;
  bool _loaded = false;

  final http.Client _inner;
  final Map<String, _Cookie> _cookies = {};

  // package:http joins repeated Set-Cookie headers with commas. Split only where a
  // new name=value pair starts, so the comma inside an Expires date is kept.
  static final _separator = RegExp(r',(?=\s*[^;,=\s]+=)');

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final secure = request.url.scheme == 'https';
    if (!_loaded) {
      _loaded = true;
      final value = await kept?.call();
      // It was Secure when it was set, and stays so.
      if (value != null && value.isNotEmpty) _cookies[remembered] = _Cookie(remembered, value, true);
    }
    final header = _cookies.values
        .where((cookie) => secure || !cookie.secure)
        // Only the sign-in routes read it.
        .where((cookie) => cookie.name != remembered || request.url.path.startsWith('/api/auth/'))
        .map((cookie) => '${cookie.name}=${cookie.value}')
        .join('; ');
    if (header.isNotEmpty) request.headers['cookie'] = header;
    final http.StreamedResponse response;
    try {
      response = await _inner.send(request);
    } on http.ClientException {
      rethrow;
    } on IOException {
      // A network that answers for the server, such as a sign-in page of a hotspot, fails the certificate check.
      throw http.ClientException('No secure connection.', request.url);
    }
    final setCookie = response.headers['set-cookie'];
    if (setCookie != null) {
      for (final raw in setCookie.split(_separator)) {
        _store(raw.trim());
      }
      if (setCookie.contains('$remembered=')) await keep?.call(_cookies[remembered]?.value);
    }
    return response;
  }

  void _store(String raw) {
    final parts = raw.split(';');
    final pair = parts.first.split('=');
    if (pair.length < 2 || pair.first.trim().isEmpty) return;
    final name = pair.first.trim();
    final value = pair.sublist(1).join('=').trim();
    var secure = false;
    var expired = value.isEmpty;
    for (final attribute in parts.skip(1)) {
      final key = attribute.split('=').first.trim().toLowerCase();
      final argument = attribute.contains('=') ? attribute.substring(attribute.indexOf('=') + 1).trim() : '';
      if (key == 'secure') secure = true;
      if (key == 'max-age' && (int.tryParse(argument) ?? 1) <= 0) expired = true;
    }
    if (expired) {
      _cookies.remove(name);
    } else {
      _cookies[name] = _Cookie(name, value, secure);
    }
  }

  @override
  void close() => _inner.close();
}

class _Cookie {
  const _Cookie(this.name, this.value, this.secure);

  final String name;
  final String value;
  final bool secure;
}
