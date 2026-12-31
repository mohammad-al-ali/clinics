import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import 'deflate_native.dart' if (dart.library.js_interop) 'deflate_web.dart';
import 'document.dart';

// The PDF of a [PatientDocument] (D111). Each page is drawn by Flutter and stored in the file as a picture: the
// letters are joined and ordered exactly as on the screen, which PDF libraries do not get right for Arabic, and no
// library is added. The price is that the text cannot be selected or searched.

/// An A5 page in points, the usual size of a prescription and readable on a phone, and the pixels per point it is drawn
/// at: about 215 per inch.
const _width = 420.0, _height = 595.0, _scale = 3.0, _margin = 34.0;

class DocumentPdf {
  const DocumentPdf(this.pages, this.bytes);

  /// The pages as pictures, for the preview. Dispose of them with [dispose].
  final List<ui.Image> pages;
  final Uint8List bytes;

  void dispose() {
    for (final page in pages) {
      page.dispose();
    }
  }
}

/// The pages as pictures: the file is made of them, and the letterhead's preview is the first one.
Future<List<ui.Image>> drawPages(PatientDocument document, Color brand) async {
  // The paper is white in the dark theme too, so the colour stays dark enough to read.
  final hsl = HSLColor.fromColor(brand);
  final ink = hsl.withLightness(hsl.lightness.clamp(0.0, 0.38)).toColor();
  ui.Image? logo;
  if (document.head?.logo case final bytes?) {
    final codec = await ui.instantiateImageCodec(bytes);
    logo = (await codec.getNextFrame()).image;
    codec.dispose();
  }
  final images = <ui.Image>[];
  try {
    for (final picture in _Pages(document, ink, logo).draw()) {
      images.add(await picture.toImage((_width * _scale).round(), (_height * _scale).round()));
      picture.dispose();
    }
  } finally {
    logo?.dispose();
  }
  return images;
}

Future<DocumentPdf> renderPdf(PatientDocument document, Color brand) async {
  final images = await drawPages(document, brand);
  final data = <Uint8List>[];
  final width = (_width * _scale).round(), height = (_height * _scale).round();
  for (final image in images) {
    final rgba = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
    final rgb = Uint8List(width * height * 3);
    for (var from = 0, to = 0; to < rgb.length; from += 4, to += 3) {
      rgb[to] = rgba[from];
      rgb[to + 1] = rgba[from + 1];
      rgb[to + 2] = rgba[from + 2];
    }
    data.add(rgb);
  }
  return DocumentPdf(images, await _file(data, width, height));
}

/// The file around the pictures: one page object, one drawing and one picture for each.
Future<Uint8List> _file(List<Uint8List> pictures, int width, int height) async {
  final out = BytesBuilder(copy: false);
  final offsets = <int>[];
  void text(String value) => out.add(latin1.encode(value));
  void object(String value) {
    offsets.add(out.length);
    text('${offsets.length} 0 obj\n$value\nendobj\n');
  }

  text('%PDF-1.4\n%\u00e2\u00e3\u00cf\u00d3\n');
  object('<< /Type /Catalog /Pages 2 0 R >>');
  object('<< /Type /Pages /Count ${pictures.length} /Kids [${[for (var i = 0; i < pictures.length; i++) '${3 + i * 3} 0 R'].join(' ')}] >>');
  for (final (index, rgb) in pictures.indexed) {
    final page = 3 + index * 3;
    object('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 $_width $_height] /Contents ${page + 1} 0 R '
        '/Resources << /XObject << /P ${page + 2} 0 R >> >> >>');
    const drawing = 'q $_width 0 0 $_height 0 0 cm /P Do Q';
    object('<< /Length ${drawing.length} >>\nstream\n$drawing\nendstream');
    final packed = await deflate(rgb);
    offsets.add(out.length);
    text('${offsets.length} 0 obj\n<< /Type /XObject /Subtype /Image /Width $width /Height $height /ColorSpace /DeviceRGB '
        '/BitsPerComponent 8 ${packed == null ? '' : '/Filter /FlateDecode '}/Length ${(packed ?? rgb).length} >>\nstream\n');
    out.add(packed ?? rgb);
    text('\nendstream\nendobj\n');
  }
  final start = out.length;
  text('xref\n0 ${offsets.length + 1}\n0000000000 65535 f \n');
  for (final offset in offsets) {
    text('${'$offset'.padLeft(10, '0')} 00000 n \n');
  }
  text('trailer\n<< /Size ${offsets.length + 1} /Root 1 0 R >>\nstartxref\n$start\n%%EOF\n');
  return out.toBytes();
}

class _Pages {
  _Pages(this.document, this.brand, this.logo);

  final PatientDocument document;
  final Color brand;
  final ui.Image? logo;

  static const _ink = Color(0xFF1B1F2A), _dim = Color(0xFF5B6270), _line = Color(0xFFD9DDE6);
  static const _inner = _width - 2 * _margin;
  static const _logoWidth = 120.0, _logoHeight = 68.0;

  final _done = <ui.Picture>[];
  late ui.PictureRecorder _recorder;
  late Canvas _canvas;
  double _y = 0;

  void _start() {
    _recorder = ui.PictureRecorder();
    _canvas = Canvas(_recorder)..scale(_scale);
    _canvas.drawRect(const Rect.fromLTWH(0, 0, _width, _height), Paint()..color = const Color(0xFFFFFFFF));
    _y = _margin;
  }

  /// How to reach the clinic, at the bottom of every page.
  late final TextPainter? _contacts = document.contacts.isEmpty ? null
      : _text(document.contacts.join('  ·  '), 10.5, color: _dim, align: TextAlign.center);

  /// Where the text stops: above the contacts.
  late final double _bottom = _height - _margin - (_contacts == null ? 0 : _contacts.height + 9);

  void _end() {
    if (_contacts case final contacts?) {
      final top = _height - _margin - contacts.height;
      _canvas.drawRect(Rect.fromLTWH(_margin, top - 7, _inner, 0.8), Paint()..color = _line);
      contacts.paint(_canvas, Offset((_width - contacts.width) / 2, top));
    }
    _done.add(_recorder.endRecording());
  }

  /// Moves to a new page when [height] does not fit on this one.
  void _need(double height) {
    if (_y + height <= _bottom || _y == _margin) return;
    _end();
    _start();
  }

  TextPainter _text(String value, double size, {Color color = _ink, bool bold = false, double width = _inner,
      TextAlign align = TextAlign.start}) => TextPainter(
    text: TextSpan(text: value, style: TextStyle(fontFamily: 'Tajawal', fontSize: size, color: color, height: 1.45,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w400)),
    textDirection: TextDirection.rtl, textAlign: align,
  )..layout(maxWidth: math.max(width, 0));

  /// Text that starts at the right edge, [indent] in.
  void _write(TextPainter painter, {double indent = 0, double after = 0}) {
    _need(painter.height);
    painter.paint(_canvas, Offset(_width - _margin - indent - painter.width, _y));
    _y += painter.height + after;
    painter.dispose();
  }

  /// [start] at the right edge and [end] at the left one, on the same line.
  void _between(String start, String end, {double size = 12, bool bold = false, Color color = _ink, double after = 4}) {
    final far = _text(end, size, bold: true, color: color);
    final near = _text(start, size, bold: bold, color: color, width: _inner - far.width - 16);
    final height = math.max(far.height, near.height);
    _need(height);
    near.paint(_canvas, Offset(_width - _margin - near.width, _y));
    far.paint(_canvas, Offset(_margin, _y));
    _y += height + after;
    far.dispose();
    near.dispose();
  }

  void _rule({Color color = _line, double thickness = 0.8, double after = 10}) {
    _canvas.drawRect(Rect.fromLTWH(_margin, _y, _inner, thickness), Paint()..color = color);
    _y += thickness + after;
  }

  /// The clinic and its doctor at the right, the logo at the left.
  void _header() {
    final logo = this.logo;
    final details = document.details;
    var beside = 0.0, logoHeight = 0.0;
    if (logo != null) {
      final fit = math.min(_logoWidth / logo.width, _logoHeight / logo.height);
      final size = Size(logo.width * fit, logo.height * fit);
      paintImage(canvas: _canvas, rect: const Offset(_margin, _margin) & size, image: logo, filterQuality: FilterQuality.high);
      beside = size.width + 14;
      logoHeight = size.height;
    }
    for (final (text, size, bold, color) in [
      (document.clinicName, 21.0, true, brand),
      if (details?.doctorName case final name?) (name, 14.0, true, _ink),
      if (details?.credentials case final credentials?) (credentials, 11.5, false, _dim),
      if (details?.licenseNumber case final number?) ('${appStrings.docLicense}: $number', 11.5, false, _dim),
    ]) {
      _write(_text(text, size, bold: bold, color: color, width: _inner - beside));
    }
    _y = math.max(_y, _margin + logoHeight) + 8;
    _rule(color: brand, thickness: 2, after: 10);
  }

  List<ui.Picture> draw() {
    _start();
    _header();
    _write(_text(document.title, 15, bold: true), after: 4);
    for (final pair in document.about) {
      // The doctor at the top of the paper is not named twice.
      if (pair.value == document.issuer && pair.value == document.details?.doctorName) continue;
      _write(_text('${pair.label}: ${pair.value}', 12.5));
    }
    _y += 6;
    _rule();
    for (final line in document.lines) {
      switch (line) {
        case DocPair(:final label, :final value, :final strong):
          if (strong) _y += 4;
          _between(label, value, size: strong ? 15 : 12.5, bold: strong, after: 6);
        case DocHeading(:final text):
          _need(60);
          _y += 8;
          _write(_text(text, 14, bold: true, color: brand), after: 6);
        case DocItem(:final title, :final details, :final amount):
          if (amount != null) {
            _between(title, amount);
          } else {
            final painters = [
              _text(title, 14, bold: true),
              for (final detail in details) _text(detail, 12, color: _dim, width: _inner - 18),
            ];
            // A medicine is never split from how to take it.
            _need(painters.fold(0.0, (sum, painter) => sum + painter.height));
            for (final (index, painter) in painters.indexed) {
              _write(painter, indent: index == 0 ? 0 : 18);
            }
            _y += 10;
          }
        case DocNote(:final text):
          _y += 4;
          _write(_text(text, 12.5), after: 6);
      }
    }
    if (document.footer case final footer?) {
      _y += 6;
      _write(_text(footer, 12, color: _dim), after: 4);
    }
    if (document.signature) {
      _need(70);
      _y += 36;
      final label = _text(appStrings.docSignature, 12, color: _dim);
      label.paint(_canvas, Offset(_margin, _y));
      label.dispose();
    }
    _end();
    _contacts?.dispose();
    return _done;
  }
}
