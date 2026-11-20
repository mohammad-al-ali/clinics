import 'package:clinics_mobile/api.dart';
import 'package:clinics_mobile/cookie_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('keeps the session cookie, survives Expires commas, and forgets it on logout', () async {
    final sent = <String?>[];
    var step = 0;
    final client = SessionCookieClient(MockClient((request) async {
      sent.add(request.headers['cookie']);
      step++;
      return switch (step) {
        1 => http.Response('', 204, headers: {
            'set-cookie': 'JSESSIONID=first; Path=/; HttpOnly; SameSite=Lax',
          }),
        2 => http.Response('', 204, headers: {
            // package:http joins repeated headers with commas.
            'set-cookie': 'JSESSIONID=rotated; Path=/; HttpOnly,'
                'tracker=x; Expires=Thu, 01 Jan 2099 00:00:00 GMT; Path=/',
          }),
        3 => http.Response('', 204, headers: {
            'set-cookie': 'JSESSIONID=; Max-Age=0; Expires=Thu, 01 Jan 1970 00:00:10 GMT; Path=/',
          }),
        _ => http.Response('', 204),
      };
    }));
    final url = Uri.parse('http://127.0.0.1:8080/api/auth/me');
    for (var request = 0; request < 4; request++) {
      await client.get(url);
    }
    expect(sent, [null, 'JSESSIONID=first', 'JSESSIONID=rotated; tracker=x', 'tracker=x']);
  });

  test('never sends a Secure cookie over plain HTTP', () async {
    final sent = <String?>[];
    final client = SessionCookieClient(MockClient((request) async {
      sent.add(request.headers['cookie']);
      return http.Response('', 204, headers: {'set-cookie': 'JSESSIONID=s; Path=/; Secure; HttpOnly'});
    }));
    await client.get(Uri.parse('https://clinic.example.test/api/auth/me'));
    await client.get(Uri.parse('https://clinic.example.test/api/auth/me'));
    await client.get(Uri.parse('http://clinic.example.test/api/auth/me'));
    expect(sent, [null, 'JSESSIONID=s', null]);
  });

  test('a native build without a server address explains the missing setting', () async {
    final api = ClinicApi(client: MockClient((request) async => http.Response('{}', 200)));
    addTearDown(api.close);
    // Tests run on the VM, which uses the native transport and its build-time origin.
    expect(api.origin, isNull);
    await expectLater(api.current(), throwsA(isA<ApiFailure>().having((error) => error.code, 'code', 'CONFIG')));
  });
}
