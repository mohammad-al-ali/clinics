// «معلومات الوصفة» (D112): the clinic's logo and the details printed around what is handed to a patient.
import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'clinic.dart';
import 'floating.dart';
import 'kit.dart';
import 'letterhead.dart';
import 'main.dart' show clinicNow;
import 'notices.dart';
import 'send/document.dart';
import 'send/pdf.dart';
import 'theme.dart';
import 'ui.dart';

/// A logo from the gallery, shrunk on the device: it is printed about 4 cm wide.
Future<Uint8List?> pickLogo() async {
  final image = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 640, maxHeight: 640);
  return image?.readAsBytes();
}

class LetterheadPage extends StatefulWidget {
  const LetterheadPage({super.key, required this.store, this.pick = pickLogo});

  final ClinicStore store;
  final Future<Uint8List?> Function() pick;

  @override
  State<LetterheadPage> createState() => _LetterheadPageState();
}

class _LetterheadPageState extends State<LetterheadPage> {
  final doctor = TextEditingController(), credentials = TextEditingController(), license = TextEditingController(),
      phone = TextEditingController(), address = TextEditingController(), hours = TextEditingController(),
      footer = TextEditingController();
  late final fields = [doctor, credentials, license, phone, address, hours, footer];

  Letterhead? stored;
  Uint8List? logo;
  ui.Image? preview;
  Timer? wait;

  /// The newest drawing asked for; an older one that ends later is dropped.
  int drawing = 0;
  bool busy = false;
  bool dirty = false;
  String? error;

  ClinicStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    unawaited(load());
  }

  @override
  void dispose() {
    wait?.cancel();
    preview?.dispose();
    for (final field in fields) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> load() async {
    setState(() => error = null);
    try {
      final loaded = await store.letterhead();
      final picture = loaded.logoId == null ? null : await store.clinicLogo(loaded);
      if (!mounted) return;
      setState(() {
        stored = loaded;
        logo = picture;
        // Never saved: the name the doctor signed up with is a start.
        doctor.text = loaded.doctorName ?? (loaded.version == 0 ? store.me.name : '');
        credentials.text = loaded.credentials ?? '';
        license.text = loaded.licenseNumber ?? '';
        phone.text = loaded.phone ?? '';
        address.text = loaded.address ?? '';
        hours.text = loaded.workingHours ?? '';
        footer.text = loaded.footer ?? '';
      });
      unawaited(draw());
    } on Exception catch (failure) {
      if (mounted) setState(() => error = failure is ApiFailure ? failure.message : context.strings.headLoadFailed);
    }
  }

  Letterhead get typed {
    String? value(TextEditingController field) => field.text.trim().isEmpty ? null : field.text.trim();
    return Letterhead(doctorName: value(doctor), credentials: value(credentials), licenseNumber: value(license),
        phone: value(phone), address: value(address), workingHours: value(hours), footer: value(footer),
        logoId: stored!.logoId, version: stored!.version);
  }

  void changed() {
    setState(() { dirty = true; error = null; });
    wait?.cancel();
    wait = Timer(const Duration(milliseconds: 500), draw);
  }

  /// Draws the page the patient gets, by the same code.
  Future<void> draw() async {
    final mine = ++drawing;
    final strings = context.strings;
    final sample = PatientDocument(title: strings.docPrescription('1'), sendTitle: '', clinicName: store.me.clinicName,
        patientName: strings.headPreviewPatient, date: clinicNow(store), signature: true,
        lines: [DocItem('1. ${strings.headPreviewMedicine}', details: ['${strings.rxDose}: …', '${strings.rxFrequency}: …'])],
        head: (details: typed, logo: logo));
    try {
      final pages = await drawPages(sample, context.glass.brandStrong);
      for (final page in pages.skip(1)) {
        page.dispose();
      }
      if (!mounted || mine != drawing) return pages.first.dispose();
      final old = preview;
      setState(() => preview = pages.first);
      old?.dispose();
    } on Exception {
      // The fields work without the preview.
    }
  }

  Future<void> chooseLogo() async {
    final messenger = Notices.of(context), strings = context.strings;
    void say(String text) => messenger.showSnackBar(SnackBar(content: Text(text)));
    final Uint8List? bytes;
    try {
      bytes = await widget.pick();
      if (bytes == null) return;
      // A file that cannot be drawn would stop every document later.
      (await ui.instantiateImageCodec(bytes)).dispose();
    } on Exception {
      say(strings.photoFailed);
      return;
    }
    await saveLogo(bytes);
  }

  Future<void> saveLogo(Uint8List? bytes) async {
    if (busy || !mounted) return;
    final messenger = Notices.of(context), strings = context.strings;
    setState(() => busy = true);
    String note;
    try {
      final saved = await store.setClinicLogo(bytes);
      note = bytes == null ? strings.headLogoRemoved : strings.headLogoSaved;
      if (mounted) {
        // Only the logo is new: a version read here would hide a change made elsewhere.
        setState(() { stored = stored!.withLogo(saved.logoId); logo = bytes; });
        unawaited(draw());
      }
    } on Exception catch (failure) {
      note = failure is ApiFailure ? failure.message : strings.headLogoFailed;
    }
    if (mounted) setState(() => busy = false);
    messenger.showSnackBar(SnackBar(content: Text(note)));
  }

  Future<void> save() async {
    if (busy) return;
    final messenger = Notices.of(context), strings = context.strings;
    FocusScope.of(context).unfocus();
    setState(() { busy = true; error = null; });
    try {
      final saved = await store.saveLetterhead(typed);
      messenger.showSnackBar(SnackBar(content: Text(strings.headSaved)));
      if (mounted) setState(() { stored = saved; dirty = false; busy = false; });
    } on Exception catch (failure) {
      if (!mounted) return;
      setState(() { busy = false; error = failure is ApiFailure ? failure.message : strings.headSaveFailed; });
    }
  }

  Future<void> confirmLeave() async {
    final discard = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: Text(dialog.strings.discardChanges),
      content: Text(dialog.strings.headNotSaved),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(dialog.strings.keepEditing)),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(dialog.strings.discard)),
      ],
    ));
    if (discard != true || !mounted) return;
    setState(() => dirty = false);
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) Navigator.pop(context);
  }

  Widget card(String title, List<Widget> children) => Padding(padding: const EdgeInsets.only(top: 12), child: Container(
    decoration: floating(context.glass), padding: const EdgeInsets.all(16),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(header: true, child: Text(title,
          style: TextStyle(color: context.glass.ink, fontSize: 17, fontWeight: FontWeight.w700))),
      const SizedBox(height: 12),
      ...children,
    ]),
  ));

  Widget field(TextEditingController controller, String label, int max, {String? hint, TextInputType? keyboard, int lines = 1,
      bool last = false}) => Padding(padding: EdgeInsets.only(bottom: last ? 0 : 12), child: TextField(
    controller: controller, enabled: !busy, maxLength: max, minLines: 1, maxLines: lines,
    textInputAction: TextInputAction.next,
    // Enter moves on: the server keeps each field on one line.
    keyboardType: keyboard ?? TextInputType.text,
    onChanged: (_) => changed(),
    decoration: InputDecoration(labelText: label, hintText: hint, counterText: ''),
  ));

  Widget logoCard() {
    final g = context.glass;
    final strings = context.strings;
    final logo = this.logo;
    return card(strings.headLogo, [
      Row(children: [
        // On white, as on the paper.
        Container(width: 96, height: 72, padding: const EdgeInsets.all(6), alignment: Alignment.center,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
              border: Border.all(color: g.stroke)),
          child: logo == null ? Icon(Icons.add_photo_alternate_rounded, size: 30, color: Colors.grey.shade500)
              : Image.memory(logo, fit: BoxFit.contain, semanticLabel: strings.headLogo)),
        const SizedBox(width: 14),
        Expanded(child: Text(strings.headLogoHint, style: TextStyle(color: g.ink2, fontSize: 14, height: 1.4))),
      ]),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        OutlinedButton.icon(onPressed: busy ? null : chooseLogo, icon: const Icon(Icons.image_rounded, size: 20),
            label: Text(logo == null ? strings.headLogoAdd : strings.headLogoChange)),
        if (logo != null) TextButton.icon(onPressed: busy ? null : () => saveLogo(null),
            icon: Icon(Icons.delete_rounded, size: 20, color: g.danger),
            label: Text(strings.headLogoRemove, style: TextStyle(color: g.danger))),
      ]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final preview = this.preview;
    return PopScope(
      canPop: !dirty || busy,
      onPopInvokedWithResult: (didPop, _) { if (!didPop && !busy) unawaited(confirmLeave()); },
      child: Scaffold(
        backgroundColor: g.background,
        bottomNavigationBar: stored == null || !dirty || MediaQuery.viewInsetsOf(context).bottom > 0 ? null
            : SaveBar(label: strings.headSave, busy: busy, error: error, onSave: save),
        body: HeaderPage(
          maxWidth: 560,
          header: HeaderBar(title: strings.headTitle, subtitle: store.me.clinicName,
              leading: HeaderButton(icon: Icons.arrow_back_rounded, tooltip: strings.back,
                  onTap: () => Navigator.maybePop(context))),
          children: [
            if (stored == null && error != null) StateCard(icon: Icons.error_outline_rounded, tone: GlassTone.danger,
                title: error!, action: strings.retry, onAction: load)
            else if (stored == null) const Padding(padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()))
            else ...[
              Notice(strings.headExplain),
              logoCard(),
              card(strings.headDoctor, [
                field(doctor, strings.headDoctorName, 120, hint: strings.headDoctorNameHint),
                field(credentials, strings.headCredentials, 160, lines: 2),
                field(license, strings.headLicense, 40, last: true),
              ]),
              card(strings.headClinic, [
                field(phone, strings.headPhone, 60, keyboard: TextInputType.phone),
                field(address, strings.headAddress, 160, lines: 2),
                field(hours, strings.headHours, 120, lines: 2),
                field(footer, strings.headFooter, 200, hint: strings.headFooterHint, lines: 3, last: true),
              ]),
              card(strings.headPreview, [
                AspectRatio(aspectRatio: 420 / 595, child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(border: Border.all(color: g.stroke)),
                  child: preview == null ? const ColoredBox(color: Colors.white)
                      : Semantics(image: true, label: strings.headPreview,
                          child: RawImage(image: preview, filterQuality: ui.FilterQuality.medium)),
                )),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}
