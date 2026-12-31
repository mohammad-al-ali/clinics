import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'appointments.dart';
import 'assistant/assistant_controller.dart';
import 'assistant/assistant_models.dart';
import 'booking.dart';
import 'clinic.dart';
import 'device_lock.dart';
import 'device_store_native.dart' if (dart.library.js_interop) 'device_store_web.dart';
import 'kit.dart';
import 'l10n/app_strings.dart';
import 'local/device_copy_native.dart' if (dart.library.js_interop) 'local/device_copy_web.dart';
import 'local/offline_line.dart';
import 'notices.dart';
import 'patients/medical.dart';
import 'patients/patient_form.dart';
import 'patients/profile.dart';
import 'patients/search.dart';
import 'session_gate.dart';
import 'shell.dart';
import 'theme.dart';
import 'ui.dart';
import 'finance.dart';
import 'statistics.dart';
import 'update.dart';
import 'update_download_native.dart' if (dart.library.js_interop) 'update_download_web.dart';
import 'visits.dart';

// Re-exported so code that imports main.dart, such as the tests, still reaches the screens.
export 'appointments.dart';
export 'booking.dart';
export 'visits.dart';
export 'update.dart';
export 'expenses.dart';
export 'expenses_page.dart';
export 'finance.dart';
export 'statistics.dart';
export 'attachments.dart';
export 'patients/medical.dart';
export 'patients/patient_form.dart';
export 'patients/profile.dart';
export 'patients/search.dart';
export 'home.dart';
export 'more.dart';
export 'profile.dart';
export 'shell.dart';
export 'staff.dart';
export 'today.dart';
export 'ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await appearance.load(readAppearance, writeAppearance);
  runApp(ClinicsApp(now: DateTime.now,
    lock: isDemoBuild ? null : (DeviceLock(readLock, writeLock)..phone = devicePhoneCopy()),
    // Fails closed: a build made without the define is the connected app with sign-in. The
    // no-login fictional-data demo exists only with --dart-define=CLINICS_DEMO=true.
    connected: !isDemoBuild,
    // The server's update policy and maintenance window. The browser always loads the newest build and a local
    // build is build 0, so those never check or prompt; they still hear of maintenance (503). The demo has no server.
    // On Android «تحديث» downloads inside the app (D94); elsewhere there is no downloader and it opens the link.
    updates: isDemoBuild ? null : UpdateService(source: HttpUpdateSource(), downloader: deviceDownloader())));
}

/// Bumped after every save, so lists underneath refresh when they are shown again.
final clinicDataRevision = ValueNotifier<int>(0);

class ClinicsApp extends StatefulWidget {
  ClinicsApp({super.key, required this.now, ClinicStore? store, this.connected = false, this.assistant, this.updates, this.lock})
    : store = store ?? DemoClinicStore(now());

  final DateTime Function() now;
  final ClinicStore store;
  final bool connected;

  /// Tests inject one. Connected builds attach the assistant after sign-in; the in-memory
  /// demo has none, so it shows no microphone.
  final AssistantController? assistant;

  /// The server's update policy and maintenance window. Null in the demo and in most tests.
  final UpdateService? updates;

  /// When this device asks for the code again (D106). Null in the demo and in most tests.
  final DeviceLock? lock;

  @override
  State<ClinicsApp> createState() => _ClinicsAppState();
}

class _ClinicsAppState extends State<ClinicsApp> {
  // Decided once: the app disposes only a controller it created.
  late final bool ownsAssistant = widget.assistant == null;
  late final AssistantController assistant = (widget.assistant ?? AssistantController())
    ..destinations = assistantDestinations;

  @override
  void dispose() {
    if (ownsAssistant) assistant.dispose();
    super.dispose();
  }

  Widget _locked(Widget child) =>
      widget.lock == null ? child : DeviceLockScope(lock: widget.lock!, child: child);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: appearance,
    builder: (context, _) => MaterialApp(
      onGenerateTitle: (context) => context.strings.appName,
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: Strings.supportedLocales,
      localizationsDelegates: const [Strings.delegate, ...GlobalMaterialLocalizations.delegates],
      theme: clinicsTheme(Brightness.light, hue: appearance.hue, solid: appearance.solid),
      darkTheme: clinicsTheme(Brightness.dark, hue: appearance.hue, solid: appearance.solid),
      themeMode: appearance.mode,
      navigatorKey: assistant.navigatorKey,
      scaffoldMessengerKey: assistant.messengerKey,
      navigatorObservers: [assistant.observer],
      builder: (context, child) {
        appStrings = context.strings;
        return UpdateGate(service: widget.updates,
            child: NoticeHost(child: _locked(OfflineLine(child: AssistantHost(assistant: assistant, child: child!)))));
      },
      // Pages are transparent, so each route paints the backdrop behind itself.
      home: GlassBackdrop(child: widget.connected ? SessionGate(lock: widget.lock,
        builder: (store, signOut) => AppShell(store: store, now: store.now, signOut: signOut),
      ) : AppShell(store: widget.store, now: widget.now)),
    ),
  );
}

DateTime clinicNow(ClinicStore store) =>
    store is ApiClinicStore ? store.now() : store is DemoClinicStore ? store.now : DateTime.now();

/// Where each assistant draft opens when the current screen cannot take it. A destination
/// returns once the screen is shown, without waiting for it to close.
/// assistant_contract_test.dart checks that every screen in openapi.yaml has an entry.
final Map<AssistantScreen, AssistantDestination> assistantDestinations = {
  AssistantScreen.today: (assistant, draft) async {
    final navigator = assistant.navigator;
    final context = assistant.dialogContext;
    if (navigator == null || context == null) return;
    if (navigator.canPop()) {
      final leave = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
        title: Text(dialog.strings.assistantLeaveTitle),
        content: Text(dialog.strings.assistantLeaveBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(dialog.strings.assistantLeaveStay)),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(dialog.strings.assistantLeaveReturn)),
        ],
      ));
      if (leave != true) return;
      navigator.popUntil((route) => route.isFirst);
    }
    assistant.tabs?.showAppointments();
    await assistant.scopeFor(AssistantScreen.today)?.widget.onDraft?.call(draft);
  },
  AssistantScreen.patientSearch: (assistant, draft) async {
    final store = assistant.store;
    final navigator = assistant.navigator;
    final context = assistant.dialogContext;
    final tabs = assistant.tabs;
    if (store == null || navigator == null || context == null) return;
    // Over an open screen, search opens on top so nothing typed there is lost.
    if (tabs == null || navigator.canPop()) {
      unawaited(open<void>(context, PatientSearch(store: store, initialQuery: draft.fields[AssistantField.query] ?? '')));
      return;
    }
    tabs.showPatients();
    await WidgetsBinding.instance.endOfFrame;
    await assistant.scopeFor(AssistantScreen.patientSearch)?.widget.onDraft?.call(draft);
  },
  AssistantScreen.patientRecord: (assistant, draft) async {
    final store = assistant.store;
    final context = assistant.dialogContext;
    final id = draft.patientId;
    if (store == null || context == null || id == null) return;
    final section = draft.fields[AssistantField.section];
    unawaited(open<void>(context, PatientPage(patient: Patient(id, '', ''), store: store,
        section: section == null ? null : RecordSection.parse(section))));
  },
  AssistantScreen.patientCreate: (assistant, draft) async {
    final store = assistant.store;
    final context = assistant.dialogContext;
    if (store == null || context == null) return;
    unawaited(open<void>(context, PatientCreatePage(store: store, draft: draft)));
  },
  AssistantScreen.patientEdit: (assistant, draft) async {
    final store = assistant.store;
    final id = draft.patientId;
    if (store == null || id == null) return;
    final patient = await store.getPatient(id);
    final context = assistant.dialogContext;
    if (context == null) return;
    unawaited(open<void>(context, PatientEdit(store: store, patient: patient, draft: draft)));
  },
  AssistantScreen.bookingCreate: (assistant, draft) async {
    final store = assistant.store;
    if (store == null) return;
    final id = draft.patientId;
    final patient = id == null ? null : await store.getPatient(id);
    final context = assistant.dialogContext;
    if (context == null) return;
    unawaited(openBooking(context, store, draft.date ?? clinicNow(store), draft: draft, patient: patient));
  },
  AssistantScreen.more: (assistant, draft) async => assistant.tabs?.showMore(),
  AssistantScreen.medicalHistoryEdit: (assistant, draft) async {
    final store = assistant.store;
    final id = draft.patientId;
    if (store == null || id == null) return;
    final patient = await store.getPatient(id);
    final context = assistant.dialogContext;
    if (context == null) return;
    unawaited(open<void>(context, MedicalHistoryPage(store: store, patient: patient, draft: draft)));
  },
  // Status changes and new times open over the current screen, so nothing typed there is lost.
  AssistantScreen.appointmentStatus: (assistant, draft) async {
    final store = assistant.store;
    final context = assistant.dialogContext;
    if (store == null || context == null) return;
    // Over the day list, that day is shown behind the window.
    final today = assistant.scopeFor(AssistantScreen.today);
    if (today != null && today.isCurrentRoute) await today.widget.onDraft?.call(draft);
    await openStatusDraft(context, store, draft, onClosed: assistant.hideNote);
  },
  AssistantScreen.visitCreate: (assistant, draft) async {
    final store = assistant.store;
    final id = draft.patientId;
    if (store == null || id == null) return;
    final patient = await store.getPatient(id);
    final context = assistant.dialogContext;
    if (context == null) return;
    unawaited(openVisitForm(context, store, patient, draft: draft));
  },
  AssistantScreen.statistics: (assistant, draft) async {
    final store = assistant.store;
    final context = assistant.dialogContext;
    if (store == null || context == null) return;
    unawaited(open<void>(context, StatisticsPage(store: store,
        period: StatsPeriod.parse(draft.fields[AssistantField.period]))));
  },
  AssistantScreen.paymentCreate: (assistant, draft) async {
    final store = assistant.store;
    final id = draft.patientId;
    if (store == null || id == null) return;
    final patient = await store.getPatient(id);
    final context = assistant.dialogContext;
    if (context == null) return;
    unawaited(openPaymentForm(context, store, patient, draft: draft));
  },
  AssistantScreen.appointmentReschedule: (assistant, draft) async {
    final store = assistant.store;
    final context = assistant.dialogContext;
    if (store == null || context == null) return;
    await openRescheduleDraft(context, store, draft, onClosed: assistant.hideNote);
  },
};
