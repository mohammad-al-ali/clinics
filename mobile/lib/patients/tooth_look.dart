import 'package:material_ui/material_ui.dart';

import '../codes.dart';
import '../theme.dart';

/// How the tooth chart draws a state: a tone of the theme and an icon, so colour is never the only sign. Both
/// themes get the same look from the tokens. SOUND and «not examined» never share one: a tooth without an
/// entry has no icon at all.
extension ToothLook on ToothState {
  GlassTone get tone => switch (this) {
    ToothState.sound => GlassTone.ok,
    ToothState.caries || ToothState.extractionNeeded => GlassTone.danger,
    ToothState.fractured || ToothState.impacted => GlassTone.warn,
    ToothState.missing => GlassTone.neutral,
    ToothState.filled || ToothState.rootCanal || ToothState.crown || ToothState.bridge || ToothState.implant =>
      GlassTone.brand,
  };

  IconData get icon => switch (this) {
    ToothState.sound => Icons.check_circle_rounded,
    ToothState.caries => Icons.warning_rounded,
    ToothState.filled => Icons.fiber_manual_record_rounded,
    ToothState.rootCanal => Icons.vertical_align_bottom_rounded,
    ToothState.crown => Icons.workspace_premium_rounded,
    ToothState.bridge => Icons.link_rounded,
    ToothState.implant => Icons.push_pin_rounded,
    ToothState.missing => Icons.block_rounded,
    ToothState.extractionNeeded => Icons.logout_rounded,
    ToothState.fractured => Icons.bolt_rounded,
    ToothState.impacted => Icons.south_east_rounded,
  };

  /// A missing tooth is drawn with a dashed outline.
  bool get dashed => this == ToothState.missing;
}

/// «٣٦» for 36: Arabic-Indic digits for the counts of the summary. Tooth codes keep Western digits, as in the
/// tooth picker and the visit form.
String arabicDigits(int number) => '$number'.replaceAllMapped(
    RegExp('[0-9]'), (match) => String.fromCharCode(0x660 + match[0]!.codeUnitAt(0) - 0x30));
