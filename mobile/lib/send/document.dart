import '../clinic.dart';
import '../codes.dart';
import '../l10n/app_strings.dart';
import '../letterhead.dart';
import '../money.dart';
import '../prescriptions.dart';
import '../ui.dart';

// What is handed to the patient (D111): a prescription, a receipt, or an account statement. One description gives both
// the WhatsApp message and the PDF page, so the two never say different things. The clinic's own notes on the account
// and the allergy warnings are never part of it.

/// One line of a [PatientDocument].
sealed class DocLine {
  const DocLine();
}

/// «الطريقة: نقدًا». A [strong] one is what the document is about.
class DocPair extends DocLine {
  const DocPair(this.label, this.value, {this.strong = false});
  final String label;
  final String value;
  final bool strong;
}

class DocHeading extends DocLine {
  const DocHeading(this.text);
  final String text;
}

/// A medicine or an account entry: its name, small lines under it, and an amount at the far end.
class DocItem extends DocLine {
  const DocItem(this.title, {this.details = const [], this.amount});
  final String title;
  final List<String> details;
  final String? amount;
}

class DocNote extends DocLine {
  const DocNote(this.text);
  final String text;
}

class PatientDocument {
  const PatientDocument({required this.title, required this.sendTitle, required this.clinicName,
    required this.patientName, required this.date, required this.lines, this.signature = false, this.issuer, this.head});

  /// «وصفة طبية رقم 5»; also the name of the file.
  final String title;

  /// «إرسال الوصفة», over the window that sends it.
  final String sendTitle;
  final String clinicName;
  final String patientName;
  final DateTime date;
  final List<DocLine> lines;

  /// A place to sign and stamp, on the page only.
  final bool signature;

  /// Who wrote it, on a prescription when this account knows the name.
  final String? issuer;

  /// The clinic's letterhead (D112); null prints the clinic's name alone.
  final PrintedHead? head;

  Letterhead? get details => head?.details;

  /// How to reach the clinic, on every document.
  List<String> get contacts => [
    // Left to right, or a number with a plus is shown backwards.
    if (details?.phone case final phone?) '${appStrings.docPhone}: \u2066$phone\u2069',
    ?details?.address,
    ?details?.workingHours,
  ];

  /// The clinic's own line, which is advice to who was prescribed something.
  String? get footer => signature ? details?.footer : null;

  PatientDocument withHead(PrintedHead head) => PatientDocument(title: title, sendTitle: sendTitle, clinicName: clinicName,
      patientName: patientName, date: date, lines: lines, signature: signature, issuer: issuer, head: head);

  String get filename => '${title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-')}.pdf';

  List<DocPair> get about => [
    DocPair(appStrings.docPatient, patientName),
    DocPair(appStrings.docDate, longDate(date)),
    if (issuer != null) DocPair(appStrings.docDoctor, issuer!),
  ];

  /// The WhatsApp message; stars make a word bold there.
  String get text {
    final out = StringBuffer('*$clinicName*\n$title\n');
    for (final pair in about) {
      out.write('\n${pair.label}: ${pair.value}');
    }
    out.write('\n');
    for (final line in lines) {
      switch (line) {
        case DocPair(:final label, :final value, :final strong): out.write(strong ? '\n*$label: $value*' : '\n$label: $value');
        case DocHeading(:final text): out.write('\n\n*$text*');
        case DocItem(:final title, :final details, :final amount):
          out.write(amount == null ? '\n\n*$title*' : '\n$title: $amount');
          for (final detail in details) {
            out.write('\n$detail');
          }
        case DocNote(:final text): out.write('\n\n$text');
      }
    }
    if (footer != null) out.write('\n\n$footer');
    if (contacts.isNotEmpty) out.write('\n\n${contacts.join('\n')}');
    return out.toString();
  }
}

/// [issuer] is the name of who wrote it, when this account knows it.
PatientDocument prescriptionDocument(ClinicStore store, Patient patient, Prescription prescription, {String? issuer}) {
  final strings = appStrings;
  return PatientDocument(
    title: strings.docPrescription('${prescription.number}'),
    sendTitle: strings.sendPrescription,
    clinicName: store.me.clinicName,
    patientName: patient.name,
    date: prescription.issuedAt,
    signature: true,
    issuer: issuer,
    lines: [
      for (final (index, line) in prescription.lines.indexed) DocItem('${index + 1}. ${line.medicine}', details: [
        if (line.dose != null) '${strings.rxDose}: ${line.dose}',
        if (line.frequency != null) '${strings.rxFrequency}: ${line.frequency}',
        if (line.duration != null) '${strings.rxDuration}: ${line.duration}',
        if (line.note != null) line.note!,
      ]),
      if (prescription.note != null) DocNote(prescription.note!),
    ],
  );
}

/// Whether [entry] is money received that still counts, so a receipt can be given for it.
bool hasReceipt(LedgerEntry entry) => entry.isPayment && !entry.isReversal && !entry.reversed;

/// [balance] is what the patient's account holds now in the payment's currency; null leaves it out.
PatientDocument receiptDocument(ClinicStore store, Patient patient, LedgerEntry payment, {String? balance}) {
  final strings = appStrings;
  return PatientDocument(
    title: strings.docReceipt,
    sendTitle: strings.sendReceipt,
    clinicName: store.me.clinicName,
    patientName: patient.name,
    date: payment.date,
    lines: [
      DocPair(strings.docPaid, formatMoney(payment.amount, payment.currency), strong: true),
      if (payment.method != null) DocPair(strings.docMethod, payment.method!.label),
      if (balance != null) _balance(balance, payment.currency),
    ],
  );
}

DocPair _balance(String balance, Currency currency, {bool strong = false}) {
  final cents = toCents(balance);
  final shown = formatMoney(fromCents(cents.abs()), currency);
  return cents < 0 ? DocPair(appStrings.docCredit, shown, strong: strong)
      : DocPair(appStrings.docRemaining, cents == 0 ? appStrings.docNothingLeft : shown, strong: strong);
}

/// The account in each currency it has: what was due and paid, oldest first, and what is left. [entries] are newest
/// first, as the ledger gives them; when older ones are missing, their sum is the first line. An entry that was
/// reversed and its reversal cancel out, so neither is shown.
PatientDocument statementDocument(ClinicStore store, Patient patient, List<LedgerEntry> entries,
    Map<Currency, String> balances, DateTime today) {
  final strings = appStrings;
  final lines = <DocLine>[];
  for (final currency in Currency.values) {
    final all = [for (final entry in entries) if (entry.currency == currency) entry];
    final balance = balances[currency] ?? '0.00';
    final earlier = toCents(balance) - all.fold<int>(0, (sum, entry) => sum + entry.effectCents);
    final known = {for (final entry in all) entry.id};
    final reversals = {for (final entry in all) if (entry.isReversal) entry.reversesId};
    final shown = [
      for (final entry in all.reversed)
        if (!(entry.isReversal && known.contains(entry.reversesId)) && !(entry.reversed && reversals.contains(entry.id))) entry,
    ];
    if (shown.isEmpty && earlier == 0) continue;
    lines.add(DocHeading(strings.docAccountIn(currency.label)));
    if (earlier != 0) {
      lines.add(DocItem(earlier > 0 ? strings.docEarlierDue : strings.docEarlierCredit,
          amount: formatMoney(fromCents(earlier.abs()), currency)));
    }
    for (final entry in shown) {
      lines.add(DocItem('${longDate(entry.date)} · ${entry.visitId != null && !entry.isPayment && !entry.isReversal
          ? strings.tagVisitFee : entry.title}', amount: formatMoney(entry.amount, currency)));
    }
    lines.add(_balance(balance, currency, strong: true));
  }
  return PatientDocument(title: strings.docStatement, sendTitle: strings.sendStatement, clinicName: store.me.clinicName,
      patientName: patient.name, date: today, lines: lines.isEmpty ? [DocNote(strings.noEntriesYet)] : lines);
}

/// Reads the account and describes it; at most the latest [pages] pages of entries.
Future<PatientDocument> loadStatement(ClinicStore store, Patient patient, DateTime today, {int pages = 10}) async {
  final entries = <LedgerEntry>[];
  for (var page = 0; page < pages; page++) {
    final next = await store.ledger(patient.id, page: page);
    entries.addAll(next);
    if (next.length < 20) break;
  }
  return statementDocument(store, patient, entries, await store.balances(patient.id), today);
}

/// The receipt with what is left, or without it when the balance cannot be read.
Future<PatientDocument> loadReceipt(ClinicStore store, Patient patient, LedgerEntry payment) async {
  String? balance;
  try {
    if (store.can('FINANCE_READ')) balance = (await store.balances(patient.id))[payment.currency];
  } on Exception {
    // The receipt is about the payment; what is left is a help.
  }
  return receiptDocument(store, patient, payment, balance: balance);
}

/// Puts the clinic's letterhead around [document].
Future<PatientDocument> withLetterhead(ClinicStore store, PatientDocument document) async {
  final details = await store.letterhead();
  return document.withHead((details: details, logo: details.logoId == null ? null : await store.clinicLogo(details)));
}
