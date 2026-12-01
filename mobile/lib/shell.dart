import 'package:material_ui/material_ui.dart';

import 'assistant/assistant_controller.dart';
import 'clinic.dart';
import 'more.dart';
import 'patients/search.dart';
import 'theme.dart';
import 'today.dart';

enum ShellTab { appointments, patients, more }

/// The selected tab. Screens reach it through [ShellScope]; assistant destinations through
/// [AssistantController.tabs].
class ShellController extends ChangeNotifier implements AssistantTabs {
  ShellTab _tab = ShellTab.appointments;

  ShellTab get tab => _tab;

  void go(ShellTab tab) {
    if (_tab == tab) return;
    _tab = tab;
    notifyListeners();
  }

  @override
  void showAppointments() => go(ShellTab.appointments);

  @override
  void showPatients() => go(ShellTab.patients);

  @override
  void showMore() => go(ShellTab.more);
}

/// Provides the shell to the screens inside it.
class ShellScope extends InheritedNotifier<ShellController> {
  const ShellScope({super.key, required ShellController shell, required super.child}) : super(notifier: shell);

  static ShellController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellScope>()?.notifier;
}

/// The signed-in app: المواعيد، المرضى، المزيد. A bottom bar on phones and a side rail from 600 px.
/// Detail screens open above it on the root navigator, so the assistant sees one route stack.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.store, required this.now, this.signOut});

  final ClinicStore store;
  final DateTime Function() now;
  final VoidCallback? signOut;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const _barHeight = 80.0;
  final shell = ShellController();
  final _visited = <ShellTab>{ShellTab.appointments};
  AssistantController? _assistant;

  @override
  void initState() {
    super.initState();
    shell.addListener(_tabChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final assistant = AssistantHost.maybeOf(context);
    if (assistant != _assistant) {
      if (_assistant?.tabs == shell) _assistant?.tabs = null;
      _assistant = assistant?..tabs = shell;
    }
  }

  void _tabChanged() {
    setState(() => _visited.add(shell.tab));
    _assistant?.screenChanged();
  }

  @override
  void dispose() {
    if (_assistant?.tabs == shell) _assistant?.tabs = null;
    shell.removeListener(_tabChanged);
    shell.dispose();
    super.dispose();
  }

  Widget _tab(ShellTab tab, double bottomBar) {
    // A tab is built when first shown, then kept, so its day, query and scroll survive switching.
    final child = !_visited.contains(tab) ? const SizedBox.shrink() : switch (tab) {
      ShellTab.appointments => TodayPage(store: widget.store, now: widget.now),
      ShellTab.patients => PatientSearch(store: widget.store, asTab: true),
      ShellTab.more => MorePage(store: widget.store, signOut: widget.signOut),
    };
    final visible = shell.tab == tab;
    return AssistantVisibility(visible: visible, bottomBar: bottomBar,
        child: ExcludeFocus(excluding: !visible, child: child));
  }

  @override
  Widget build(BuildContext context) => ShellScope(
    shell: shell,
    child: PopScope(
      // Back on another tab returns to المواعيد before leaving the app.
      canPop: shell.tab == ShellTab.appointments,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) shell.go(ShellTab.appointments);
      },
      child: LayoutBuilder(builder: (context, box) {
        final g = context.glass;
        final window = windowClass(box.maxWidth);
        final compact = window == WindowClass.compact;
        final tabs = IndexedStack(index: shell.tab.index, children: [
          for (final tab in ShellTab.values) _tab(tab, compact ? _barHeight : 0),
        ]);
        if (compact) {
          return Scaffold(
            body: tabs,
            bottomNavigationBar: DecoratedBox(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: g.stroke2))),
              child: NavigationBar(
              height: _barHeight,
              selectedIndex: shell.tab.index,
              onDestinationSelected: (index) => shell.go(ShellTab.values[index]),
              destinations: const [
                NavigationDestination(icon: Icon(Icons.calendar_month_outlined),
                    selectedIcon: Icon(Icons.calendar_month), label: 'المواعيد'),
                NavigationDestination(icon: Icon(Icons.people_alt_outlined),
                    selectedIcon: Icon(Icons.people_alt), label: 'المرضى'),
                NavigationDestination(icon: Icon(Icons.menu_rounded), label: 'المزيد'),
              ],
            )),
          );
        }
        final extended = window == WindowClass.expanded;
        return Scaffold(body: Row(children: [
          NavigationRail(
            extended: extended,
            minExtendedWidth: 200,
            labelType: extended ? NavigationRailLabelType.none : NavigationRailLabelType.all,
            selectedIndex: shell.tab.index,
            onDestinationSelected: (index) => shell.go(ShellTab.values[index]),
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Container(width: 48, height: 48,
                decoration: BoxDecoration(gradient: g.fill, borderRadius: BorderRadius.circular(14),
                    boxShadow: g.glow),
                child: Icon(Icons.medical_services_outlined, color: g.onBrand)),
            ),
            destinations: const [
              NavigationRailDestination(icon: Icon(Icons.calendar_month_outlined),
                  selectedIcon: Icon(Icons.calendar_month), label: Text('المواعيد')),
              NavigationRailDestination(icon: Icon(Icons.people_alt_outlined),
                  selectedIcon: Icon(Icons.people_alt), label: Text('المرضى')),
              NavigationRailDestination(icon: Icon(Icons.menu_rounded), label: Text('المزيد')),
            ],
          ),
          VerticalDivider(width: 1, color: g.stroke2),
          Expanded(child: tabs),
        ]));
      }),
    ),
  );
}
