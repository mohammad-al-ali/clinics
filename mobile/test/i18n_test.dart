// Guards the translation keys (D66): no interface text in mobile/lib outside the .arb files.
//
// A failure lists each literal as file:line. Move the text to lib/l10n/app_ar.arb, run `flutter gen-l10n`, and use
// `context.strings.key` (or `appStrings.key` without a context). Only what is not interface text, such as demo
// records or letters used to fold a search, may stay, marked with `// i18n-ignore: reason` on its line, or between
// `// i18n-ignore-start: reason` and `// i18n-ignore-end`.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Reference data kept as data files, not as keys: countries' and places' names. Another language needs its own list.
const exemptFiles = {'lib/dial_codes.dart', 'lib/syria_places.dart'};

final arabic = RegExp(r'[\u0600-\u06FF\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF]');

/// Where a literal in any script is shown to the user.
final shown = RegExp(r'(?:\b(?:Text|SelectableText)\(|\b(?:labelText|hintText|helperText|errorText|counterText|'
    r'suffixText|prefixText|tooltip|semanticsLabel|semanticLabel|label|title|subtitle|message):)\s*(?:const\s+)?$');

final letter = RegExp(r'\p{L}', unicode: true);

/// «file:line: text» for every unmarked interface text in [source].
List<String> findings(String path, String source) {
  final lines = source.split('\n');
  final ignored = <int>{};
  var open = 0;
  for (var index = 0; index < lines.length; index++) {
    if (lines[index].contains('// i18n-ignore-start')) open = index + 1;
    if (open > 0 || lines[index].contains('// i18n-ignore:')) ignored.add(index + 1);
    if (lines[index].contains('// i18n-ignore-end')) open = 0;
  }
  return [
    if (open > 0) '$path:$open: i18n-ignore-start without i18n-ignore-end',
    for (final literal in lex(source))
      if (!ignored.contains(literal.line) &&
          (literal.parts.any(arabic.hasMatch) ||
              // Escape sequences such as \n or \u200E are not words.
              shown.hasMatch(source.substring(0, literal.start)) &&
                  literal.parts.any((part) => letter.hasMatch(
                      part.replaceAll(RegExp(r'\\u\{[0-9a-fA-F]+\}|\\u[0-9a-fA-F]{4}|\\.'), '')))))
        '$path:${literal.line}: ${lines[literal.line - 1].trim()}',
  ];
}

void main() {
  test('the check finds interface text and accepts marked data', () {
    const sample = '''
// 'تعليق'
final a = 'مرحبا';
final b = Text('Hello');
final c = Text('\${d}%');
final e = 'نور'; // i18n-ignore: demo record
// i18n-ignore-start: demo records
final f = 'عمر';
// i18n-ignore-end
final g = 'x \${h('عليه')}';
''';
    expect(findings('s.dart', sample).map((finding) => finding.split(':')[1]), ['2', '3', '9']);
  });

  test('no interface text is written in the code', () {
    final found = <String>[];
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
      final path = file.path.replaceAll(r'\', '/');
      if (!path.endsWith('.dart') || exemptFiles.contains(path)) continue;
      // Generated from the .arb files.
      if (RegExp(r'^lib/l10n/strings(_\w+)?\.dart$').hasMatch(path)) continue;
      found.addAll(findings(path, file.readAsStringSync()));
    }
    expect(found, isEmpty, reason: 'Move these texts to lib/l10n/app_ar.arb:\n${found.join('\n')}');
  });

  test('the Android app name is a string resource', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:label="@string/app_name"'));
  });
}

// A small reader of Dart string literals, comments skipped and interpolations followed.
class Lit {
  Lit(this.start, this.end, this.line);
  final int start;
  int end;
  final int line;
  final parts = <String>[]; // literal chunks
  final interps = <String>[]; // interpolation sources
  bool raw = false;
}

/// Returns every string literal in [s], including ones nested in interpolations.
List<Lit> lex(String s) {
  final out = <Lit>[];
  var i = 0, line = 1;
  bool isId(String c) => RegExp(r'[A-Za-z0-9_$]').hasMatch(c);
  late void Function(bool inInterp) code;
  void string(bool raw, int start) {
    final q = s[i];
    final triple = s.startsWith(q * 3, i);
    final delim = triple ? q * 3 : q;
    i += delim.length;
    final lit = Lit(start, 0, line)..raw = raw;
    out.add(lit);
    var buf = StringBuffer();
    while (i < s.length && !s.startsWith(delim, i)) {
      final c = s[i];
      if (!raw && c == r'\') {
        buf.write(s.substring(i, i + 2));
        i += 2;
        continue;
      }
      if (!raw && c == r'$') {
        lit.parts.add(buf.toString());
        buf = StringBuffer();
        i++;
        final from = i;
        if (s[i] == '{') {
          i++;
          code(true);
          lit.interps.add(s.substring(from + 1, i - 1));
        } else {
          while (i < s.length && isId(s[i]) && s[i] != r'$') {
            i++;
          }
          lit.interps.add(s.substring(from, i));
        }
        continue;
      }
      if (c == '\n') line++;
      buf.write(c);
      i++;
    }
    i += delim.length;
    lit.parts.add(buf.toString());
    lit.end = i;
  }

  code = (inInterp) {
    var depth = 0;
    while (i < s.length) {
      final c = s[i];
      if (c == '\n') {
        line++;
        i++;
      } else if (s.startsWith('//', i)) {
        while (i < s.length && s[i] != '\n') {
          i++;
        }
      } else if (s.startsWith('/*', i)) {
        var n = 0;
        do {
          if (s.startsWith('/*', i)) {
            n++;
            i += 2;
          } else if (s.startsWith('*/', i)) {
            n--;
            i += 2;
          } else {
            if (s[i] == '\n') line++;
            i++;
          }
        } while (n > 0 && i < s.length);
      } else if (c == 'r' && i + 1 < s.length && (s[i + 1] == "'" || s[i + 1] == '"') && (i == 0 || !isId(s[i - 1]))) {
        final st = i;
        i++;
        string(true, st);
      } else if (c == "'" || c == '"') {
        string(false, i);
      } else if (c == '{') {
        depth++;
        i++;
      } else if (c == '}') {
        i++;
        if (inInterp && depth == 0) return;
        depth--;
      } else {
        i++;
      }
    }
  };
  code(false);
  out.sort((a, b) => a.start.compareTo(b.start));
  return out;
}
