import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'sender.dart';

DocumentSender deviceSender() => const AndroidSender();

/// ShareChannel.kt does what a link cannot: passing a file.
class AndroidSender implements DocumentSender {
  const AndroidSender();

  static const _channel = MethodChannel('clinics/share');

  /// WhatsApp's own scheme, so the message goes to the app on the phone and never through a web address.
  @override
  Future<Handed> text(String message, String? number) async {
    try {
      final sent = await launchUrl(whatsAppMessage(message, number), mode: LaunchMode.externalApplication);
      return sent ? Handed.passed : Handed.failed;
    } on PlatformException {
      return Handed.failed;
    }
  }

  @override
  Future<Handed> pdf(Uint8List bytes, String filename, String? number) async =>
      await _call('send', bytes, filename, number) ? Handed.passed : Handed.failed;

  @override
  Future<bool> open(Uint8List bytes, String filename) => _call('open', bytes, filename, null);

  Future<bool> _call(String method, Uint8List bytes, String filename, String? number) async {
    try {
      await _channel.invokeMethod<void>(method, {'bytes': bytes, 'name': filename, 'number': number});
      return true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
