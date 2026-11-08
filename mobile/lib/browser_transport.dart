import 'package:http/http.dart' as http;

http.Client browserTransport() =>
    throw UnsupportedError('The connected client currently targets Flutter web.');
