import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// [bytes] packed as zlib, which a PDF reads as FlateDecode; null in a browser that cannot (Safari before 16.4).
Future<Uint8List?> deflate(Uint8List bytes) async {
  try {
    final pair = web.CompressionStream('deflate');
    final packed = web.Blob([bytes.toJS].toJS).stream()
        .pipeThrough(web.ReadableWritablePair(readable: pair.readable, writable: pair.writable));
    return (await web.Response(packed).arrayBuffer().toDart).toDart.asUint8List();
  } catch (_) {
    return null;
  }
}
