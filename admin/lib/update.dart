/// The admin app's own update (D108): ask the server for the newest build, and offer it in a window.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'update_native.dart' if (dart.library.js_interop) 'update_web.dart';
import 'widgets.dart';

/// The build of this app, set by the admin-release workflow. 0 in any other build, which then never offers an update.
const builtNumber = int.fromEnvironment('ADMIN_BUILD');

/// The newest build, as `GET /admin/api/app-update` describes it.
class AppUpdate {
  const AppUpdate({required this.build, required this.versionName, required this.apkUrl, required this.sha256,
    required this.sizeBytes});

  factory AppUpdate.fromJson(Map json) => AppUpdate(build: json['build'] as int,
      versionName: json['versionName'] as String, apkUrl: Uri.parse(json['apkUrl'] as String),
      sha256: json['sha256'] as String, sizeBytes: json['sizeBytes'] as int);

  final int build;
  final String versionName;
  final Uri apkUrl;
  final String sha256;
  final int sizeBytes;
}

/// Android has not yet been told that this app may install packages; its settings were opened.
class InstallNotAllowed implements Exception {
  const InstallNotAllowed();
}

/// What only the phone can do. Replaced in tests; null where an APK cannot be installed.
abstract interface class UpdateInstaller {
  /// Downloads the APK, checks its size and SHA-256, and opens Android's installer, which asks to confirm.
  /// Throws [InstallNotAllowed], or any other exception when the file could not be fetched or checked.
  Future<void> run(AppUpdate update, void Function(double) progress);
}

/// The installer of this device.
UpdateInstaller? deviceInstaller() => platformInstaller();

Future<void> showUpdate(BuildContext context, AppUpdate update, UpdateInstaller installer) => showDialog<void>(
    context: context, barrierDismissible: false, builder: (_) => _UpdateWindow(update: update, installer: installer));

class _UpdateWindow extends StatefulWidget {
  const _UpdateWindow({required this.update, required this.installer});
  final AppUpdate update;
  final UpdateInstaller installer;

  @override
  State<_UpdateWindow> createState() => _UpdateWindowState();
}

class _UpdateWindowState extends State<_UpdateWindow> {
  bool busy = false;
  double done = 0;
  String? problem;

  Future<void> _run() async {
    final t = context.t;
    setState(() { busy = true; problem = null; done = 0; });
    try {
      await widget.installer.run(widget.update, (value) {
        if (mounted) setState(() => done = value);
      });
      if (mounted) setState(() => busy = false);
    } on InstallNotAllowed {
      if (mounted) setState(() { busy = false; problem = t.updateAllow; });
    } on Exception {
      if (mounted) setState(() { busy = false; problem = t.updateFailed; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AlertDialog(
      key: const ValueKey('update-window'),
      title: Text(t.updateTitle),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t.updateAbout),
        if (busy) ...[
          const SizedBox(height: 16),
          LinearProgressIndicator(value: done),
        ],
        if (problem case final text?) Problem(text),
      ]),
      actions: [
        // Closing does not stop a download that already runs; the installer still opens when it ends.
        TextButton(key: const ValueKey('update-later'), onPressed: () => Navigator.of(context).pop(),
            child: Text(t.updateLater)),
        FilledButton(key: const ValueKey('update-now'), onPressed: busy ? null : _run,
            child: Text(busy ? t.wait : t.updateNow)),
      ],
    );
  }
}
