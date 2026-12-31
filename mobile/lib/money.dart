/// Amounts are text or whole minor units, never floating point, so a typed «0.1» is never changed
/// on the way to the server (D28). Two decimals at most; Arabic-Indic digits are accepted.
library;

import 'codes.dart';
import 'l10n/app_strings.dart';

/// «١٢٫٥٠» or «12,5» as the server's text «12.50», or null when it is not a positive amount of at
/// most 12 digits and 2 decimals.
String? parseAmount(String input) {
  final digits = input.trim()
      .replaceAllMapped(RegExp('[٠-٩]'), (match) => '${match[0]!.codeUnitAt(0) - 0x660}') // i18n-ignore: digit normalization
      .replaceAllMapped(RegExp('[۰-۹]'), (match) => '${match[0]!.codeUnitAt(0) - 0x6f0}') // i18n-ignore: digit normalization
      .replaceAll('٫', '.') // i18n-ignore: digit normalization
      .replaceAll('٬', '') // i18n-ignore: digit normalization
      .replaceAll(' ', '');
  // A comma is a thousands separator, or a decimal comma when it is the only separator before 1-2 digits.
  final normalized = RegExp(r'^\d+,\d{1,2}$').hasMatch(digits) ? digits.replaceAll(',', '.') : digits.replaceAll(',', '');
  final match = RegExp(r'^(\d{1,12})(?:\.(\d{1,2}))?$').firstMatch(normalized);
  if (match == null) return null;
  final whole = match.group(1)!;
  final cents = (match.group(2) ?? '').padRight(2, '0');
  if (int.parse(whole) == 0 && int.parse(cents) == 0) return null;
  return '${int.parse(whole)}.$cents';
}

/// The amount text of the server («50000.00», «-20.50») in hundredths.
int toCents(String amount) {
  final negative = amount.startsWith('-');
  final parts = amount.replaceFirst('-', '').split('.');
  final value = int.parse(parts[0]) * 100 + (parts.length > 1 ? int.parse(parts[1].padRight(2, '0').substring(0, 2)) : 0);
  return negative ? -value : value;
}

String fromCents(int cents) {
  final sign = cents < 0 ? '-' : '';
  final value = cents.abs();
  return '$sign${value ~/ 100}.${(value % 100).toString().padLeft(2, '0')}';
}

/// «50,000 ل.س» or «20.50 $»: Western digits, thousands separated, decimals only when needed.
String formatMoney(String amount, Currency currency) {
  final negative = amount.startsWith('-');
  final parts = amount.replaceFirst('-', '').split('.');
  final grouped = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (match) => ',');
  final decimals = parts.length > 1 && parts[1] != '00' ? '.${parts[1].padRight(2, '0')}' : '';
  return '${negative ? '-' : ''}$grouped$decimals ${currency.symbol}';
}

/// What a balance means for the doctor: positive is owed by the patient.
String balanceText(String amount, Currency currency) {
  final cents = toCents(amount);
  if (cents == 0) return appStrings.balanceNone;
  final shown = formatMoney(fromCents(cents.abs()), currency);
  return cents > 0 ? appStrings.balanceOwes(shown) : appStrings.balanceCredit(shown);
}

/// «100.00» as «100», so a field shows what was typed; nothing for no amount.
String plainAmount(String? amount) =>
    amount == null ? '' : amount.endsWith('.00') ? amount.substring(0, amount.length - 3) : amount;
