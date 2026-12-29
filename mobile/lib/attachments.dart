import 'dart:async';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import 'api.dart';
import 'clinic.dart';
import 'floating.dart';
import 'kit.dart';
import 'l10n/app_strings.dart';
import 'main.dart' show clinicDataRevision;
import 'open_bytes_native.dart' if (dart.library.js_interop) 'open_bytes_web.dart';
import 'theme.dart';
import 'ui.dart';
import 'notices.dart';

/// Where a new file comes from. The picker is injected so tests need no device.
typedef PickedFile = ({String name, Uint8List bytes});
enum FileSource { camera, gallery, files }

typedef FilePicker = Future<PickedFile?> Function(FileSource source);

/// The picker the app uses; tests replace it, since they have no device.
FilePicker attachmentPicker = pickFromDevice;

/// The device's pickers. Photos are scaled down and re-encoded so a phone photo stays under 5 MiB.
Future<PickedFile?> pickFromDevice(FileSource source) async {
  if (source == FileSource.files) {
    final file = await openFile(acceptedTypeGroups: [
      XTypeGroup(label: appStrings.filesPdfOrImage, extensions: const ['pdf', 'jpg', 'jpeg', 'png'],
          mimeTypes: const ['application/pdf', 'image/jpeg', 'image/png']),
    ]);
    return file == null ? null : (name: file.name, bytes: await file.readAsBytes());
  }
  final image = await ImagePicker().pickImage(
      source: source == FileSource.camera ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 2400, maxHeight: 2400, imageQuality: 85);
  return image == null ? null : (name: image.name, bytes: await image.readAsBytes());
}

String sizeText(int bytes) => bytes >= 1024 * 1024
    ? appStrings.filesSizeMegabytes((bytes / (1024 * 1024)).toStringAsFixed(1))
    : appStrings.filesSizeKilobytes((bytes / 1024).ceil());

/// A patient's files: add from the camera, the gallery, or the device's files; open images in a
/// zoomable viewer and PDFs in the browser.
class AttachmentsCard extends StatefulWidget {
  const AttachmentsCard({super.key, required this.store, required this.patient, required this.attachments,
    required this.onRetry, this.picker, this.canAdd = true});

  final ClinicStore store;
  final Patient patient;
  final Future<List<Attachment>> attachments;
  final VoidCallback onRetry;
  final FilePicker? picker;

  /// Whether this account may add files; without it the list is only read.
  final bool canAdd;

  @override
  State<AttachmentsCard> createState() => _AttachmentsCardState();
}

class _AttachmentsCardState extends State<AttachmentsCard> {
  bool uploading = false;

  void say(String text) => Notices.of(context)
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> add() async {
    final strings = context.strings;
    final source = await showModalBottomSheet<FileSource>(context: context, showDragHandle: true,
        builder: (sheet) => SafeArea(child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: SettingCard(children: [
            SettingRow(icon: Icons.photo_camera_rounded, title: strings.takePhoto, subtitle: strings.takePhotoHint,
                onTap: () => Navigator.pop(sheet, FileSource.camera)),
            SettingRow(icon: Icons.photo_library_rounded, title: strings.fromGallery, tone: GlassTone.ok,
                onTap: () => Navigator.pop(sheet, FileSource.gallery)),
            SettingRow(icon: Icons.folder_open_rounded, title: strings.fromFiles, subtitle: strings.fromFilesHint,
                tone: GlassTone.warn, onTap: () => Navigator.pop(sheet, FileSource.files)),
          ]),
        )));
    if (source == null || !mounted) return;
    PickedFile? file;
    try {
      file = await (widget.picker ?? attachmentPicker)(source);
    } on Exception {
      if (mounted) say(context.strings.cameraUnavailable);
      return;
    }
    if (file == null || !mounted) return;
    // The type and size are checked here first, so a wrong file is not uploaded for nothing.
    final problem = attachmentProblem(file.bytes);
    if (problem != null) {
      say(problem);
      return;
    }
    setState(() => uploading = true);
    try {
      await widget.store.uploadAttachment(widget.patient.id, filename: file.name, bytes: file.bytes);
      clinicDataRevision.value++;
      if (mounted) say(context.strings.fileAdded);
    } on Exception catch (failure) {
      if (mounted) say(failure is ApiFailure ? failure.message : context.strings.fileUploadFailed);
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  Future<void> view(Attachment attachment) async {
    final messenger = Notices.of(context);
    final navigator = Navigator.of(context);
    try {
      final bytes = await widget.store.downloadAttachment(widget.patient.id, attachment);
      if (!mounted) return;
      if (attachment.isImage) {
        unawaited(navigator.push(GlassPageRoute<void>(builder: (_) => ImageViewer(attachment: attachment, bytes: bytes))));
      } else if (!await openBytes(bytes, attachment.mediaType, attachment.filename)) {
        messenger.showSnackBar(SnackBar(content: Text(context.strings.pdfUnavailable)));
      }
    } on Exception catch (failure) {
      messenger.showSnackBar(SnackBar(content: Text(failure is ApiFailure ? failure.message : context.strings.fileOpenFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return FutureBuilder<List<Attachment>>(future: widget.attachments, builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
      }
      if (snapshot.hasError) {
        return StateCard(icon: Icons.error_outline_rounded, title: strings.filesLoadFailed, tone: GlassTone.danger,
            action: strings.retry, onAction: widget.onRetry);
      }
      final g = context.glass;
      final items = snapshot.data!;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.canAdd) ...[
          PillButton(uploading ? strings.uploadingFile : strings.addFile, icon: Icons.add_rounded, filled: true,
              height: 50, onTap: uploading ? null : add),
          const SizedBox(height: 12),
        ],
        if (items.isEmpty) StateCard(icon: Icons.folder_open_rounded, title: strings.noFilesYet,
            hint: widget.canAdd ? strings.noFilesHint : null),
        for (final item in items) Padding(padding: const EdgeInsets.only(bottom: 10), child: Pressable(
          radius: 22, onTap: () => view(item),
          child: Container(
            decoration: floating(g, radius: 22), padding: const EdgeInsets.all(12),
            child: Row(children: [
              IconBubble(item.isImage ? Icons.image_rounded : Icons.picture_as_pdf_rounded, size: 44,
                  tone: item.isImage ? GlassTone.brand : GlassTone.danger),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(item.filename, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: g.ink, fontSize: 16, fontWeight: FontWeight.w600)),
                Text('${longDate(item.createdAt)} · ${sizeText(item.sizeBytes)}',
                    style: TextStyle(color: g.ink2, fontSize: 13.5)),
              ])),
              Icon(Icons.chevron_right_rounded, color: g.ink3),
            ]),
          ),
        )),
      ]);
    });
  }
}

/// A photo or scan you can pinch and drag.
class ImageViewer extends StatelessWidget {
  const ImageViewer({super.key, required this.attachment, required this.bytes});

  final Attachment attachment;
  final Uint8List bytes;

  @override
  Widget build(BuildContext context) => Theme(
    // Always the dark tokens: the image sits on a black scrim in both themes, so the bar and
    // the message must stay light.
    data: clinicsTheme(Brightness.dark, hue: context.glass.hue),
    child: Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: Text(attachment.filename, overflow: TextOverflow.ellipsis)),
      body: InteractiveViewer(maxScale: 8, child: Center(child: Image.memory(bytes, fit: BoxFit.contain,
          semanticLabel: attachment.filename,
          errorBuilder: (context, _, _) => Text(context.strings.imageShowFailed, style: TextStyle(color: context.glass.ink))))),
    ),
  );
}
