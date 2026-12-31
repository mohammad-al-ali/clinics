import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:web/web.dart' as web;

import '../open_bytes_web.dart';
import 'sender.dart';

DocumentSender deviceSender() => const BrowserSender();

/// On a phone's browser the message and the file go to WhatsApp as in the app. On a computer the message is copied and
/// the file downloaded beside the open chat: a link holding the message would leave a prescription in the browser's
/// history.
class BrowserSender implements DocumentSender {
  const BrowserSender();

  /// An iPad says it is a Mac, but it has a touch screen.
  bool get _phone => switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.iOS => true,
    TargetPlatform.macOS => web.window.navigator.maxTouchPoints > 1,
    _ => false,
  };

  void _chat(String? number) {
    if (number != null) web.window.open('https://wa.me/$number', '_blank', 'noopener');
  }

  @override
  Future<Handed> text(String message, String? number) async {
    if (_phone) {
      web.window.location.href = whatsAppMessage(message, number).toString();
      return Handed.passed;
    }
    // The tab opens within the click; the copy may wait.
    final copied = Clipboard.setData(ClipboardData(text: message));
    _chat(number);
    try {
      await copied;
      return Handed.pasteIt;
    } on PlatformException {
      return Handed.failed;
    }
  }

  @override
  Future<Handed> pdf(Uint8List bytes, String filename, String? number) async {
    final file = web.File([bytes.toJS].toJS, filename, web.FilePropertyBag(type: 'application/pdf'));
    if (_phone) {
      try {
        final data = web.ShareData(files: [file].toJS);
        if (web.window.navigator.canShare(data)) {
          await web.window.navigator.share(data).toDart;
          return Handed.passed;
        }
      } catch (error) {
        // Closing the share window is a choice, not a failure.
        if (error.toString().contains('AbortError')) return Handed.passed;
      }
    }
    final url = web.URL.createObjectURL(file);
    (web.document.createElement('a') as web.HTMLAnchorElement)
      ..href = url
      ..download = filename
      ..click();
    _chat(number);
    return Handed.attachIt;
  }

  @override
  Future<bool> open(Uint8List bytes, String filename) => openBytes(bytes, 'application/pdf', filename);
}
