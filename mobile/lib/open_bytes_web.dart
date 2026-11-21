import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Opens a file in a new browser tab from memory. Returns false when the browser blocks it.
Future<bool> openBytes(Uint8List bytes, String mediaType, String filename) async {
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mediaType));
  final url = web.URL.createObjectURL(blob);
  return web.window.open(url, '_blank') != null;
}
