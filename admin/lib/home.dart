import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'clinics.dart';
import 'dashboard.dart';
import 'devices.dart';
import 'more.dart';
import 'plans.dart';
import 'releases.dart';
import 'update.dart';
import 'widgets.dart';

/// The five parts of the app, phone first.
class Home extends StatefulWidget {
  const Home({super.key, required this.api, required this.onSignOut, this.installer, this.build = builtNumber});
  final AdminApi api;

  /// Replaced in tests, as [build] is; the app uses the device's.
  final UpdateInstaller? installer;
  final int build;
  final Future<void> Function() onSignOut;

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _offerFingerprint();
      await _offerUpdate();
    });
  }

  /// A newer build than this one is offered in a window at every sign-in until it is installed (D108). A check that
  /// fails says nothing: it is not a reason to disturb the owner.
  Future<void> _offerUpdate() async {
    final installer = widget.installer ?? deviceInstaller();
    if (installer == null || widget.build <= 0) return;
    final AppUpdate? update;
    try {
      update = await widget.api.appUpdate();
    } on Object {
      return;
    }
    if (!mounted || update == null || update.build <= widget.build) return;
    await showUpdate(context, update, installer);
  }

  /// After a full sign-in with the password and the code, a phone that has a fingerprint and is not trusted yet is offered
  /// the fingerprint once (D92). Without the native side nothing is offered.
  Future<void> _offerFingerprint() async {
    final keys = widget.api.keys;
    if (!await keys.isAvailable() || await keys.trusted() != null || await keys.offerDeclined()) return;
    if (!mounted) return;
    await showFingerprintOffer(context, widget.api);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final titles = [t.overview, t.clinics, t.plans, t.releases, t.more];
    return Scaffold(
      appBar: AppBar(title: Text(titles[index])),
      // Each part loads again when it is opened, so a change made in another part is seen.
      body: SafeArea(child: switch (index) {
        0 => DashboardPage(key: const ValueKey('overview'), api: widget.api),
        1 => ClinicsPage(key: const ValueKey('clinics'), api: widget.api),
        2 => PlansPage(key: const ValueKey('plans'), api: widget.api),
        3 => ReleasesPage(key: const ValueKey('releases'), api: widget.api),
        _ => MorePage(key: const ValueKey('more'), api: widget.api, onSignOut: widget.onSignOut),
      }),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (chosen) => setState(() => index = chosen),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.insights_rounded), label: t.overview),
          NavigationDestination(icon: const Icon(Icons.local_hospital_rounded), label: t.clinics),
          NavigationDestination(icon: const Icon(Icons.sell_rounded), label: t.plans),
          NavigationDestination(icon: const Icon(Icons.system_update_rounded), label: t.releases),
          NavigationDestination(icon: const Icon(Icons.more_horiz_rounded), label: t.more),
        ],
      ),
    );
  }
}
