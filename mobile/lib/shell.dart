import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'assistant/assistant_controller.dart';
import 'booking.dart';
import 'brand_mark.dart';
import 'clinic.dart';
import 'floating.dart';
import 'home.dart';
import 'kit.dart';
import 'l10n/strings.dart';
import 'more.dart';
import 'patients/search.dart';
import 'profile.dart';
import 'quick_actions.dart';
import 'quick_add.dart';
import 'theme.dart';
import 'today.dart';
import 'ui.dart';

enum ShellTab { home, appointments, patients, more }

/// The selected tab, and the way from any tab to the account. Screens reach it through [ShellScope];
/// assistant destinations through [AssistantController.tabs].
class ShellController extends ChangeNotifier implements AssistantTabs {
  ShellController({required this.store, required this.openAccount});

  final ClinicStore store;
  final VoidCallback openAccount;

  ShellTab _tab = ShellTab.home;
  DateTime? _wantedDay;

  /// The day the appointments tab shows; the bar's booking button books on it from that tab.
  DateTime? viewedDay;

  ShellTab get tab => _tab;

  void go(ShellTab tab) {
    if (_tab == tab) return;
    _tab = tab;
    notifyListeners();
  }

  /// Opens the appointments tab on [day].
  void showDay(DateTime day) {
    _wantedDay = day;
    _tab = ShellTab.appointments;
    notifyListeners();
  }

  /// The day asked for by [showDay], once.
  DateTime? takeWantedDay() {
    final day = _wantedDay;
    _wantedDay = null;
    return day;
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

/// The account's picture in the corner of every tab; it opens «حسابي». Nothing outside the shell.
class AccountButton extends StatelessWidget {
  const AccountButton({super.key});

  @override
  Widget build(BuildContext context) {
    final shell = ShellScope.maybeOf(context);
    if (shell == null) return const SizedBox.shrink();
    return Pressable(radius: 24, onTap: shell.openAccount, child: Tooltip(message: context.strings.myAccount,
        child: AccountAvatar(store: shell.store)));
  }
}

/// The signed-in app: الرئيسية، المواعيد، المرضى، المزيد. A floating bar on phones and a side rail from
/// 600 px. Detail screens open above it on the root navigator, so the assistant sees one route stack.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.store, required this.now, this.signOut});

  final ClinicStore store;
  final DateTime Function() now;
  final VoidCallback? signOut;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late final shell = ShellController(store: widget.store, openAccount: _openAccount);
  final _visited = <ShellTab>{ShellTab.home};
  AssistantController? _assistant;

  @override
  void initState() {
    super.initState();
    shell.addListener(_tabChanged);
    unawaited(_loadPhoto());
  }

  Future<void> _loadPhoto() async {
    try {
      await widget.store.loadPhoto();
    } on ApiFailure {
      // The initials stay.
    }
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

  void _openAccount() => open<void>(context, AccountPage(store: widget.store, signOut: widget.signOut));

  void _book() => openBooking(context, widget.store,
      shell.tab == ShellTab.appointments ? shell.viewedDay ?? widget.now() : widget.now());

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
      ShellTab.home => HomePage(store: widget.store, now: widget.now),
      ShellTab.appointments => TodayPage(store: widget.store, now: widget.now),
      ShellTab.patients => PatientSearch(store: widget.store, asTab: true),
      ShellTab.more => MorePage(store: widget.store),
    };
    final visible = shell.tab == tab;
    return AssistantVisibility(visible: visible, bottomBar: bottomBar,
        child: ExcludeFocus(excluding: !visible, child: child));
  }

  bool get _canBook => widget.store.can('APPOINTMENTS_WRITE');

  /// What the + button offers on a long press; the same list as the home screen's tiles.
  List<QuickAction> get _quick => quickActions(this, widget.store, _book);

  @override
  Widget build(BuildContext context) => ShellScope(
    shell: shell,
    child: PopScope(
      // Back on another tab returns to الرئيسية before leaving the app.
      canPop: shell.tab == ShellTab.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) shell.go(ShellTab.home);
      },
      child: LayoutBuilder(builder: (context, box) {
        final g = context.glass;
        final window = windowClass(box.maxWidth);
        final compact = window == WindowClass.compact;
        final tabs = IndexedStack(index: shell.tab.index, children: [
          for (final tab in ShellTab.values) _tab(tab, compact ? ShellBar.height : 0),
        ]);
        if (compact) {
          final assistant = _assistant;
          return Scaffold(
            // The pages scroll behind the floating bar and keep its height clear at their end.
            extendBody: true,
            body: tabs,
            bottomNavigationBar: assistant == null ? ShellBar(selected: shell.tab, onSelect: shell.go,
                onBook: _canBook ? _book : null, quick: _quick)
                : ListenableBuilder(listenable: assistant, builder: (context, _) => ShellBar(
                    selected: shell.tab, onSelect: shell.go, onBook: _canBook ? _book : null, quick: _quick,
                    // The assistant's layer draws its microphone in the gap.
                    microphone: assistant.capabilities.enabled && AssistantHost.microphoneInBar)),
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
                decoration: BoxDecoration(gradient: g.fill, borderRadius: BorderRadius.circular(16)),
                child: const Center(child: BrandMark(size: 32))),
            ),
            destinations: [
              for (final tab in ShellTab.values) NavigationRailDestination(icon: Icon(tab.icon),
                  selectedIcon: Icon(tab.selectedIcon), label: Text(tab.label(context.strings))),
            ],
          ),
          VerticalDivider(width: 1, color: g.stroke2),
          Expanded(child: tabs),
        ]));
      }),
    ),
  );
}

extension on ShellTab {
  IconData get icon => switch (this) {
    ShellTab.home => Icons.home_outlined,
    ShellTab.appointments => Icons.calendar_month_outlined,
    ShellTab.patients => Icons.people_alt_outlined,
    ShellTab.more => Icons.grid_view_outlined,
  };

  IconData get selectedIcon => switch (this) {
    ShellTab.home => Icons.home_rounded,
    ShellTab.appointments => Icons.calendar_month_rounded,
    ShellTab.patients => Icons.people_alt_rounded,
    ShellTab.more => Icons.grid_view_rounded,
  };

  String label(Strings strings) => switch (this) {
    ShellTab.home => strings.tabHome,
    ShellTab.appointments => strings.tabAppointments,
    ShellTab.patients => strings.tabPatients,
    ShellTab.more => strings.tabMore,
  };
}

/// The floating bar of phones: two tabs, the raised round button, two tabs. The button is the assistant's
/// microphone when the server offers the assistant, and otherwise books an appointment.
class ShellBar extends StatelessWidget {
  const ShellBar({super.key, required this.selected, required this.onSelect, this.onBook, this.quick = const [],
    this.microphone = false});

  final ShellTab selected;
  final ValueChanged<ShellTab> onSelect;

  /// A tap on the + button. Null for a role that may not book: then a tap opens the [quick] tray instead.
  final VoidCallback? onBook;

  /// What a long press on the + button offers: slide onto one and let go. Empty hides the button when it
  /// cannot book either.
  final List<QuickAction> quick;

  /// Leaves the gap empty for the microphone, which the assistant's layer draws there.
  final bool microphone;

  static const _bar = 68.0, _raise = 24.0, buttonSize = 60.0;

  /// Without the margin or the system's own inset below it.
  static const height = _bar + _raise;

  /// The space below the bar.
  static double bottomMargin(BuildContext context) {
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    return inset < 12 ? 12 : inset;
  }

  /// The round button's distance from the bottom of the window.
  static double buttonBottom(BuildContext context) => bottomMargin(context) + height - buttonSize;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final showAdd = onBook != null || quick.isNotEmpty;
    final middle = microphone || showAdd;
    Widget item(ShellTab tab) {
      final on = tab == selected;
      final color = on ? (g.isDark ? g.brandStrong : g.brand) : g.ink3;
      return Expanded(child: Pressable(radius: 20, selected: on, onTap: () => onSelect(tab), child: SizedBox(
        height: _bar,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(on ? tab.selectedIcon : tab.icon, size: 25, color: color),
          const SizedBox(height: 2),
          FittedBox(fit: BoxFit.scaleDown, child: Text(tab.label(strings), maxLines: 1, style: TextStyle(color: color,
              fontSize: 12.5, fontWeight: on ? FontWeight.w700 : FontWeight.w500))),
        ]),
      )));
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, bottomMargin(context)),
      child: SizedBox(height: height, child: Stack(alignment: Alignment.bottomCenter, children: [
        Container(
          height: _bar,
          decoration: floating(g, radius: 26),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(children: [
            item(ShellTab.home), item(ShellTab.appointments),
            if (middle) const SizedBox(width: buttonSize + 12),
            item(ShellTab.patients), item(ShellTab.more),
          ]),
        ),
        if (showAdd && !microphone) Align(alignment: Alignment.topCenter,
            child: QuickAddButton(actions: quick, onTap: onBook, size: buttonSize)),
      ])),
    );
  }
}
