import 'dart:typed_data';

import '../api.dart';
import '../clinic.dart';
import 'sender_native.dart' if (dart.library.js_interop) 'sender_web.dart';

/// What happened when something was handed to WhatsApp. Nothing tells the app whether it was sent.
enum Handed {
  /// WhatsApp, or the device's own share window, has it.
  passed,

  /// The message is copied and the chat is open: the person pastes it.
  pasteIt,

  /// The file is downloaded and the chat is open: the person attaches it.
  attachIt,

  failed,
}

/// Hands a document to another app. [number] is the patient's in full, digits only; without one the person picks the
/// chat.
abstract interface class DocumentSender {
  Future<Handed> text(String message, String? number);
  Future<Handed> pdf(Uint8List bytes, String filename, String? number);

  /// Opens the file in the device's own viewer, which also prints it.
  Future<bool> open(Uint8List bytes, String filename);
}

/// Replaced by tests.
DocumentSender documentSender = deviceSender();

/// WhatsApp opened on [number]'s chat with [message] ready to send.
Uri whatsAppMessage(String message, String? number) =>
    Uri.parse('whatsapp://send?${number == null ? '' : 'phone=$number&'}text=${Uri.encodeComponent(message)}');

/// A phone as written in the record, in full and in digits only. A local number starting with 0 takes the clinic's
/// country code; numbers with + or 00 keep theirs. Null when it cannot be told in full.
String? whatsAppNumber(String phone, String? countryCode) {
  final digits = phone.replaceAllMapped(RegExp('[٠-٩]'), (match) => '${match[0]!.codeUnitAt(0) - 0x660}') // i18n-ignore: digit parsing
      .replaceAll(RegExp(r'[^0-9+]'), '');
  final String number;
  if (digits.startsWith('+')) {
    number = digits.substring(1);
  } else if (digits.startsWith('00')) {
    number = digits.substring(2);
  } else if (digits.startsWith('0')) {
    // A local number needs the clinic's country code; without it the message would reach someone else.
    if (countryCode == null) return null;
    number = countryCode + digits.substring(1);
  } else {
    number = digits;
  }
  return number.length < 8 || number.contains('+') ? null : number;
}

/// The number [patient]'s documents go to, or null when the record has none that is complete.
String? patientNumber(ClinicStore store, Patient patient) =>
    whatsAppNumber(patient.phone, store is ApiClinicStore ? store.countryCode : '963');
