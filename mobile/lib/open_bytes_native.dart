import 'dart:typed_data';

/// Opening a PDF outside the app is not built for Android yet (sharing arrives with the Android
/// release). Returns false so the screen can say so.
Future<bool> openBytes(Uint8List bytes, String mediaType, String filename) async => false;
