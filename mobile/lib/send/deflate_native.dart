import 'dart:io';
import 'dart:typed_data';

/// [bytes] packed as zlib, which a PDF reads as FlateDecode; null when this platform cannot.
Future<Uint8List?> deflate(Uint8List bytes) async => Uint8List.fromList(zlib.encode(bytes));
