import 'dart:async';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import 'api.dart';
import 'clinic.dart';
import 'main.dart' show clinicDataRevision;
import 'open_bytes_native.dart' if (dart.library.js_interop) 'open_bytes_web.dart';
import 'theme.dart';
import 'ui.dart';

/// Where a new file comes from. The picker is injected so tests need no device.
typedef PickedFile = ({String name, Uint8List bytes});
enum FileSource { camera, gallery, files }

typedef FilePicker = Future<PickedFile?> Function(FileSource source);

/// The picker the app uses; tests replace it, since they have no device.
FilePicker attachmentPicker = pickFromDevice;

/// The device's pickers. Photos are scaled down and re-encoded so a phone photo stays under 5 MiB.
Future<PickedFile?> pickFromDevice(FileSource source) async {
  if (source == FileSource.files) {
    final file = await openFile(acceptedTypeGroups: const [
      XTypeGroup(label: 'PDF أو صورة', extensions: ['pdf', 'jpg', 'jpeg', 'png'],
          mimeTypes: ['application/pdf', 'image/jpeg', 'image/png']),
    ]);
    return file == null ? null : (name: file.name, bytes: await file.readAsBytes());
  }
  final image = await ImagePicker().pickImage(
      source: source == FileSource.camera ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 2400, maxHeight: 2400, imageQuality: 85);
  return image == null ? null : (name: image.name, bytes: await image.readAsBytes());
}

String sizeText(int bytes) => bytes >= 1024 * 1024
    ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} م.ب'
    : '${(bytes / 1024).ceil()} ك.ب';

/// A patient's files: add from the camera, the gallery, or the device's files; open images in a
/// zoomable viewer and PDFs in the browser.
class AttachmentsCard extends StatefulWidget {
  const AttachmentsCard({super.key, required this.store, required this.patient, required this.attachments,
    required this.onRetry, this.picker});

  final ClinicStore store;
  final Patient patient;
  final Future<List<Attachment>> attachments;
  final VoidCallback onRetry;
  final FilePicker? picker;

  @override
  State<AttachmentsCard> createState() => _AttachmentsCardState();
}

class _AttachmentsCardState extends State<AttachmentsCard> {
  bool uploading = false;

  void say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> add() async {
    final source = await showModalBottomSheet<FileSource>(context: context, showDragHandle: true,
        builder: (sheet) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('التقاط صورة'),
              subtitle: const Text('للأشعة وصور الفم'), onTap: () => Navigator.pop(sheet, FileSource.camera)),
          ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('من المعرض'),
              onTap: () => Navigator.pop(sheet, FileSource.gallery)),
          ListTile(leading: const Icon(Icons.folder_open_outlined), title: const Text('من الملفات'),
              subtitle: const Text('PDF أو JPG أو PNG حتى 5 ميغابايت'),
              onTap: () => Navigator.pop(sheet, FileSource.files)),
        ])));
    if (source == null || !mounted) return;
    PickedFile? file;
    try {
      file = await (widget.picker ?? attachmentPicker)(source);
    } on Exception {
      if (mounted) say('تعذّر فتح الكاميرا أو الملفات على هذا الجهاز.');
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
      if (mounted) say('أُضيف الملف');
    } on Exception catch (failure) {
      if (mounted) say(failure is ApiFailure ? failure.message : 'تعذّر رفع الملف. حاول مجددًا.');
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  Future<void> view(Attachment attachment) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final bytes = await widget.store.downloadAttachment(widget.patient.id, attachment);
      if (!mounted) return;
      if (attachment.isImage) {
        unawaited(navigator.push(GlassPageRoute<void>(builder: (_) => ImageViewer(attachment: attachment, bytes: bytes))));
      } else if (!await openBytes(bytes, attachment.mediaType, attachment.filename)) {
        messenger.showSnackBar(const SnackBar(content: Text('فتح ملفات PDF غير متاح على هذا الجهاز بعد، وهو متاح في المتصفح.')));
      }
    } on Exception catch (failure) {
      messenger.showSnackBar(SnackBar(content: Text(failure is ApiFailure ? failure.message : 'تعذّر فتح الملف.')));
    }
  }

  @override
  Widget build(BuildContext context) => Surface(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
    child: FutureBuilder<List<Attachment>>(future: widget.attachments, builder: (context, snapshot) {
      final header = Row(children: [
        const Expanded(child: Text('الملفات', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
        TextButton.icon(onPressed: uploading ? null : add, icon: const Icon(Icons.add, size: 18),
            label: Text(uploading ? 'جارٍ الرفع' : 'إضافة ملف')),
      ]);
      if (snapshot.connectionState != ConnectionState.done) {
        return Column(children: [header, const Padding(padding: EdgeInsets.all(8),
            child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)))]);
      }
      if (snapshot.hasError) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          header, const Text('تعذّر تحميل الملفات.'),
          TextButton(onPressed: widget.onRetry, child: const Text('إعادة المحاولة')),
        ]);
      }
      final g = context.glass;
      final items = snapshot.data!;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        header,
        if (items.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('لا توجد ملفات بعد. أضف أشعة أو صورة أو تقريرًا.', style: TextStyle(color: g.ink2))),
        for (final item in items) InkWell(
          onTap: () => view(item),
          borderRadius: BorderRadius.circular(12),
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(children: [
            Container(width: 40, height: 40,
                decoration: BoxDecoration(color: g.brandSoft, borderRadius: BorderRadius.circular(12)),
                child: Icon(item.isImage ? Icons.image_outlined : Icons.picture_as_pdf_outlined,
                    color: g.brandStrong, size: 20)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item.filename, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              Text('${longDate(item.createdAt)} · ${sizeText(item.sizeBytes)}',
                  style: TextStyle(color: g.ink2, fontSize: 13)),
            ])),
            Icon(Icons.chevron_right, color: g.ink2),
          ])),
        ),
      ]);
    }),
  );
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
          errorBuilder: (context, _, _) => Text('تعذّر عرض الصورة.', style: TextStyle(color: context.glass.ink))))),
    ),
  );
}
