import 'dart:ui' show Locale;

import 'strings.dart';

export 'strings.dart' show Strings;

/// The interface texts for code that has no [BuildContext]: coded-value labels, API messages, stores and
/// controllers (D66). Widgets use `context.strings`, which rebuilds them when the language changes.
///
/// `ClinicsApp` keeps it on the app's language. It starts as Arabic, the only language so far.
/// Never keep a text taken from it in a `const`, a `static final` or a top-level variable: it would not follow a
/// language change. Use a getter.
Strings appStrings = lookupStrings(const Locale('ar'));
