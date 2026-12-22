import 'package:glass_ui/glass_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'demo.dart';
import 'device_keys.dart';
import 'home.dart';
import 'l10n/strings.dart';
import 'sign_in.dart';

void main() => runApp(const AdminApp());

class AdminApp extends StatelessWidget {
  const AdminApp({super.key, this.api});

  /// Replaced in tests; the app makes its own.
  final AdminApi? api;

  @override
  Widget build(BuildContext context) => MaterialApp(
    onGenerateTitle: (context) => Strings.of(context).appName,
    debugShowCheckedModeBanner: false,
    locale: const Locale('ar'),
    supportedLocales: Strings.supportedLocales,
    localizationsDelegates: const [Strings.delegate, ...GlobalMaterialLocalizations.delegates],
    theme: glassTheme(brightness: Brightness.light, fontFamily: 'Tajawal', bodySize: 16),
    darkTheme: glassTheme(brightness: Brightness.dark, fontFamily: 'Tajawal', bodySize: 16),
    // Pages are transparent in this theme: the backdrop paints behind them.
    home: GlassBackdrop(child: Gate(api: api)),
  );
}

/// Sign-in until the server gives the full token, then the app. Nothing is kept on the device, so the app
/// always opens on sign-in (D79).
class Gate extends StatefulWidget {
  const Gate({super.key, this.api});
  final AdminApi? api;

  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  late final AdminApi api = (widget.api ?? (demoMode
      ? AdminApi(client: demoClient(), origin: demoOrigin, keys: DemoDeviceKeys(prompt: _demoFingerprint))
      : AdminApi()))..onExpired = _expired;
  bool expired = false;

  /// The review build has no phone key store: this window stands for the system's fingerprint prompt.
  Future<bool> _demoFingerprint(String purpose) async {
    if (!mounted) return false;
    final t = Strings.of(context);
    return await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: Text(t.demoFingerprintTitle),
      content: Text(t.demoFingerprintBody),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(t.cancel)),
        FilledButton(key: const ValueKey('demo-fingerprint-ok'), onPressed: () => Navigator.pop(dialog, true),
            child: Text(t.demoFingerprintMatch)),
      ],
    )) ?? false;
  }

  void _expired() {
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() => expired = true);
  }

  Future<void> _signOut() async {
    try {
      await api.logout();
    } on AdminFailure {
      // The token is dropped from memory either way; the server ends it by itself when idle.
    }
    if (mounted) setState(() => expired = false);
  }

  @override
  void dispose() {
    api.onExpired = null;
    api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => api.signedIn
      ? Home(api: api, onSignOut: _signOut)
      : SignIn(api: api, notice: expired ? Strings.of(context).sessionEnded : null,
          onSignedIn: () => setState(() => expired = false));
}
