import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../appointments.dart';
import '../assistant/assistant_controller.dart';
import '../assistant/assistant_models.dart';
import '../attachments.dart';
import '../booking.dart';
import '../clinic.dart';
import '../codes.dart';
import '../finance.dart';
import '../floating.dart';
import '../kit.dart';
import '../l10n/strings.dart';
import '../main.dart' show clinicDataRevision, clinicNow;
import '../money.dart';
import '../theme.dart';
import '../ui.dart';
import '../visits.dart';
import 'diagnosis.dart';
import 'medical.dart';
import 'patient_form.dart';
import 'plan.dart';
import 'prescriptions.dart';
import 'tooth_chart.dart';
import '../notices.dart';

/// A WhatsApp link for a phone as written in the record. A local number starting with 0 takes
/// the clinic's country code; numbers with + or 00 keep theirs.
String? whatsAppLink(String phone, String? countryCode) {
  final digits = phone.replaceAllMapped(RegExp('[٠-٩]'), (match) => '${match[0]!.codeUnitAt(0) - 0x660}') // i18n-ignore: digit parsing
      .replaceAll(RegExp(r'[^0-9+]'), '');
  final String number;
  if (digits.startsWith('+')) {
    number = digits.substring(1);
  } else if (digits.startsWith('00')) {
    number = digits.substring(2);
  } else if (digits.startsWith('0')) {
    // A local number needs the clinic's country code; without it the link would reach someone else.
    if (countryCode == null) return null;
    number = countryCode + digits.substring(1);
  } else {
    number = digits;
  }
  return number.length < 8 || number.contains('+') ? null : 'https://wa.me/$number';
}

class PatientPage extends StatefulWidget {
  const PatientPage({super.key, required this.patient, required this.store, this.section});
  final Patient patient;
  final ClinicStore store;

  /// A part of the record to scroll to when it opens, as the assistant asks (D29).
  final RecordSection? section;

  @override
  State<PatientPage> createState() => _PatientPageState();
}

class _PatientPageState extends State<PatientPage> {
  late Future<(Patient, MedicalHistory)> record;

  /// Upcoming, then past. Loaded apart, so a failure here leaves the rest of the record usable.
  late Future<(List<Arrival>, List<Arrival>)> appointments;
  late Future<List<DentalVisit>> visits;
  late Future<Map<Currency, String>> balances;
  late Future<List<LedgerEntry>> ledger;
  late Future<List<Attachment>> attachments;
  final medicalKey = GlobalKey();
  final appointmentsKey = GlobalKey();
  final visitsKey = GlobalKey();
  bool scrolled = false;
  _Part part = _Part.overview;

  @override
  void initState() {
    super.initState();
    load();
    clinicDataRevision.addListener(refresh);
  }

  @override
  void dispose() {
    clinicDataRevision.removeListener(refresh);
    super.dispose();
  }

  void load() {
    final id = widget.patient.id;
    record = Future(() async => (await widget.store.getPatient(id), await widget.store.medicalHistory(id)));
    appointments = Future(() async => (await widget.store.patientAppointments(id, upcoming: true),
        await widget.store.patientAppointments(id, upcoming: false)));
    visits = Future(() async => await widget.store.visits(id));
    balances = Future(() async => await widget.store.balances(id));
    ledger = Future(() async => await widget.store.ledger(id));
    attachments = Future(() async => await widget.store.attachments(id));
  }

  /// Scrolls to the section the assistant named, once the record has loaded.
  void showSection() {
    if (scrolled || widget.section == null) return;
    scrolled = true;
    if (widget.section == RecordSection.visits && store.can('VISITS_READ')) part = _Part.visits;
    final key = switch (widget.section!) {
      RecordSection.medical => medicalKey,
      RecordSection.appointments => appointmentsKey,
      RecordSection.visits => visitsKey,
    };
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = key.currentContext;
      if (target != null) Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 300));
    });
  }

  Future<void> recordVisit(Patient current) async {
    await openVisitForm(context, widget.store, current);
    if (mounted) setState(load);
  }

  void refresh() { if (mounted) setState(load); }

  Future<void> edit(Patient current) async {
    await open<void>(context, PatientEdit(store: widget.store, patient: current));
    if (mounted) setState(load);
  }

  Future<void> launch(String url) async {
    final opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      Notices.of(context).showSnackBar(SnackBar(content: Text(context.strings.cannotOpenApp)));
    }
  }

  ClinicStore get store => widget.store;

  /// The parts of the record this account may open, in the order of the tabs.
  List<(_Part, String)> parts(Strings strings) => [
    (_Part.overview, strings.tabOverview),
    if (store.can('VISITS_READ')) (_Part.visits, strings.tabVisits),
    if (store.can('VISITS_READ')) (_Part.teeth, strings.tabTeeth),
    if (store.can('VISITS_READ')) (_Part.diagnosis, strings.tabDiagnosis),
    if (store.can('PRESCRIPTIONS_READ')) (_Part.prescriptions, strings.tabPrescriptions),
    if (store.can('FINANCE_READ')) (_Part.money, strings.tabMoney),
    if (store.can('FILES_READ')) (_Part.files, strings.tabFiles),
  ];

  Widget back(BuildContext context) => HeaderButton(icon: Icons.arrow_back_rounded,
      tooltip: context.strings.back, onTap: () => Navigator.maybePop(context));

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return AssistantScope(
      screen: AssistantScreen.patientRecord,
      patientId: widget.patient.id,
      child: Scaffold(
        body: FutureBuilder<(Patient, MedicalHistory)>(future: record, builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done || snapshot.hasError) {
            return HeaderPage(
              maxWidth: 660,
              header: HeaderBar(title: strings.patientFile, leading: back(context)),
              children: [
                const SizedBox(height: 16),
                if (snapshot.hasError) StateCard(icon: Icons.error_outline_rounded, title: strings.patientLoadFailed,
                    tone: GlassTone.danger, action: strings.retry, onAction: () => setState(load))
                else const Center(child: CircularProgressIndicator()),
              ],
            );
          }
          final (current, history) = snapshot.data!;
          return body(context, current, history);
        }),
      ),
    );
  }

  Widget body(BuildContext context, Patient current, MedicalHistory history) {
    final g = context.glass;
    final strings = context.strings;
    showSection();
    final today = clinicNow(store);
    final whatsApp = current.phone.isEmpty ? null
        : whatsAppLink(current.phone, store is ApiClinicStore ? (store as ApiClinicStore).countryCode : '963');
    final summary = current.summary(today);
    final shown = parts(strings);
    if (!shown.any((entry) => entry.$1 == part)) part = _Part.overview;
    // A phone needs eight teeth of 44 pixels across, so the tooth chart takes what the page margin leaves and
    // the rest of the tab is padded to the usual margin.
    final width = MediaQuery.sizeOf(context).width;
    final gutter = pageGutter(width);
    final onTeeth = part == _Part.teeth;
    final bodyGutter = onTeeth ? ((width - 8 * minToothWidth) / 2).clamp(0.0, gutter).toDouble() : gutter;
    Widget margin(Widget child) => child is ToothChartCard || bodyGutter == gutter ? child
        : Padding(padding: EdgeInsets.symmetric(horizontal: gutter - bodyGutter), child: child);

    final quick = <Widget>[
      if (current.phone.isNotEmpty) _QuickAction(icon: Icons.call_rounded, label: strings.callAction,
          tone: GlassTone.ok, onTap: () => launch('tel:${current.phone.replaceAll(' ', '')}')),
      if (whatsApp != null) _QuickAction(icon: Icons.chat_rounded, label: strings.whatsAppAction,
          tone: GlassTone.ok, onTap: () => launch(whatsApp)),
      if (store.can('APPOINTMENTS_WRITE')) _QuickAction(icon: Icons.event_available_rounded,
          label: strings.bookAppointmentAction, tone: GlassTone.brand,
          onTap: () => openBooking(context, store, today, patient: current)),
      if (store.can('VISITS_WRITE')) _QuickAction(icon: Icons.medical_services_rounded,
          label: strings.recordVisitAction, tone: GlassTone.brand, onTap: () => recordVisit(current)),
    ];

    return HeaderPage(
      maxWidth: onTeeth ? 820 : 660,
      bodyGutter: onTeeth ? bodyGutter : null,
      header: Column(children: [
        HeaderBar(title: strings.patientFile, leading: back(context), actions: [
          if (store.can('PATIENTS_WRITE')) HeaderButton(icon: Icons.edit_rounded, tooltip: strings.editPatient,
              onTap: () => edit(current)),
        ]),
        const SizedBox(height: 10),
        // One compact row, so the record's content starts high on a phone.
        Row(children: [
          ExcludeSemantics(child: Container(width: 52, height: 52, alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: g.onBrand.withValues(alpha: 0.22),
                border: Border.all(color: g.onBrand.withValues(alpha: 0.9), width: 2)),
            child: Text(initialsOf(current.name), maxLines: 1, textScaler: TextScaler.noScaling,
                style: TextStyle(color: g.onBrand, fontSize: 18, fontWeight: FontWeight.w700, height: 1.2)))),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(current.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: g.onBrand, fontSize: 20, fontWeight: FontWeight.w700, height: 1.3)),
            DefaultTextStyle.merge(
              style: TextStyle(color: g.onBrand.withValues(alpha: 0.9), fontSize: 14.5, height: 1.4),
              child: Wrap(children: [
                if (summary.isNotEmpty) Text(summary),
                if (summary.isNotEmpty) const Text(' · '),
                // Isolated left to right, so the digits keep their order inside the Arabic line.
                Text(current.phone.isEmpty ? strings.noPhone : '\u2066${current.phone}\u2069'),
              ]),
            ),
          ])),
        ]),
      ]),
      overlap: quick.isEmpty ? null : Container(
        decoration: floating(g), padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Row(children: [for (final action in quick) Expanded(child: action)]),
      ),
      children: [for (final child in <Widget>[
        const SizedBox(height: 14),
        if (history.alerts.isNotEmpty) ...[
          Container(
            decoration: floating(g), padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                IconBubble(Icons.warning_rounded, tone: GlassTone.danger, size: 32),
                const SizedBox(width: 10),
                Text(strings.medicalAlerts, style: TextStyle(color: g.ink, fontSize: 16, fontWeight: FontWeight.w700)),
              ]),
              const SizedBox(height: 10),
              AlertChips(history.alerts),
            ]),
          ),
          const SizedBox(height: 12),
        ],
        if (current.profileIncomplete) ...[
          Align(alignment: AlignmentDirectional.centerStart, child: ActionChip(
            avatar: Icon(Icons.error_outline_rounded, color: g.warn, size: 18),
            backgroundColor: g.warnSoft,
            side: BorderSide(color: g.warn.withValues(alpha: 0.35)),
            label: Text(current.phone.isEmpty ? context.strings.patientIncompleteWithPhone
                : context.strings.patientIncomplete, softWrap: true, maxLines: 2),
            onPressed: () => edit(current),
          )),
          const SizedBox(height: 12),
        ],
        if (store.can('FINANCE_READ')) ...[
          _BalanceCard(balances: balances, canRecord: store.can('FINANCE_WRITE'),
              onRecord: () => openPaymentForm(context, store, current)),
          const SizedBox(height: 12),
        ],
        if (shown.length > 1) ...[
          _PartTabs(parts: shown, current: part, onSelect: (value) => setState(() => part = value)),
          const SizedBox(height: 14),
        ],
        ...switch (part) {
          _Part.overview => [
            if (store.can('VISITS_READ')) ...[
              PlanCard(store: store, patient: current),
              const SizedBox(height: 12),
            ],
            KeyedSubtree(key: medicalKey, child: MedicalCard(store: store, patient: current, history: history)),
            const SizedBox(height: 12),
            KeyedSubtree(key: appointmentsKey, child: PatientAppointments(appointments: appointments, store: store,
                today: today, onRetry: () => setState(load))),
            const SizedBox(height: 12),
            _Details(patient: current),
          ],
          _Part.visits => [
            KeyedSubtree(key: visitsKey, child: VisitsCard(visits: visits, onRecord: store.can('VISITS_WRITE') ? () => recordVisit(current) : null,
                onRetry: () => setState(load))),
          ],
          _Part.teeth => [
            ToothChartCard(store: store, patient: current, inset: gutter - bodyGutter),
          ],
          _Part.diagnosis => [
            DiagnosisCard(store: store, patient: current),
          ],
          _Part.prescriptions => [
            PrescriptionsCard(store: store, patient: current),
          ],
          _Part.money => [
            AccountCard(store: store, patient: current, balances: balances, ledger: ledger,
                onRetry: () => setState(load)),
          ],
          _Part.files => [
            AttachmentsCard(store: store, patient: current, attachments: attachments, onRetry: () => setState(load),
                canAdd: store.can('FILES_WRITE')),
          ],
        },
        // Room to scroll the last card clear of the microphone.
        const SizedBox(height: 72),
      ]) margin(child)],
    );
  }
}

enum _Part { overview, visits, teeth, diagnosis, prescriptions, money, files }

/// One of the buttons that overlap the header: a coloured icon over a short word.
class _QuickAction extends StatelessWidget {
  const _QuickAction({required this.icon, required this.label, required this.tone, required this.onTap});

  final IconData icon;
  final String label;
  final GlassTone tone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(radius: 18, onTap: onTap, label: label, child: Padding(
    padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      IconBubble(icon, tone: tone, size: 42),
      const SizedBox(height: 6),
      FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1,
          style: TextStyle(color: context.glass.ink, fontSize: 13, fontWeight: FontWeight.w600))),
    ]),
  ));
}

/// What the patient owes, in each currency, with the way to record a payment. Shown only to those who
/// may read the accounts (D33); while it loads or fails it takes no room, since the money tab says why.
class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.balances, required this.canRecord, required this.onRecord});

  final Future<Map<Currency, String>> balances;
  final bool canRecord;
  final VoidCallback onRecord;

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<Currency, String>>(future: balances, builder: (context, snapshot) {
    if (!snapshot.hasData) return const SizedBox.shrink();
    final g = context.glass;
    final strings = context.strings;
    final owed = [
      for (final currency in Currency.values)
        if (toCents(snapshot.data![currency] ?? '0.00') != 0) balanceText(snapshot.data![currency]!, currency),
    ];
    return Container(
      decoration: floating(g), padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 12, 14),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(strings.balanceDue, style: TextStyle(color: g.ink2, fontSize: 14)),
          Text(owed.isEmpty ? strings.noBalanceDue : owed.join(' · '),
              style: TextStyle(color: g.ink, fontSize: 18, fontWeight: FontWeight.w700, height: 1.4)),
        ])),
        if (canRecord) ...[
          const SizedBox(width: 10),
          SizedBox(width: 166, child: PillButton(strings.recordPayment, icon: Icons.payments_rounded, filled: true,
              height: 46, onTap: onRecord)),
        ],
      ]),
    );
  });
}

/// The least width a part's label needs at its full size.
const _tabWidth = 88.0;

/// The parts of the record as one row of choices; the chosen one is filled.
class _PartTabs extends StatefulWidget {
  const _PartTabs({required this.parts, required this.current, required this.onSelect});

  final List<(_Part, String)> parts;
  final _Part current;
  final ValueChanged<_Part> onSelect;

  @override
  State<_PartTabs> createState() => _PartTabsState();
}

class _PartTabsState extends State<_PartTabs> {
  final scroll = ScrollController();

  /// The width of one part in the scrolling row, set by the last layout.
  double width = _tabWidth;

  @override
  void initState() {
    super.initState();
    // The page drops this row when it scrolls far away and builds it again: the chosen part is brought back.
    WidgetsBinding.instance.addPostFrameCallback((_) => _center(animate: false));
  }

  @override
  void didUpdateWidget(_PartTabs old) {
    super.didUpdateWidget(old);
    if (old.current != widget.current) WidgetsBinding.instance.addPostFrameCallback((_) => _center());
  }

  @override
  void dispose() { scroll.dispose(); super.dispose(); }

  /// Slides the row so the chosen part sits in the middle, which shows its neighbours on both sides. Only this
  /// row moves: the page keeps its place.
  void _center({bool animate = true}) {
    if (!mounted || !scroll.hasClients) return;
    final index = widget.parts.indexWhere((entry) => entry.$1 == widget.current);
    if (index < 0) return;
    final position = scroll.position;
    final target = (index * width + width / 2 - position.viewportDimension / 2)
        .clamp(0.0, position.maxScrollExtent);
    if (!animate) return scroll.jumpTo(target);
    scroll.animateTo(target, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final parts = widget.parts;
    // Every label keeps one readable size. On a wide screen the parts share the row. On a phone the row scrolls
    // under the finger, and each part is sized so the last one in view shows only half: that half says there
    // are more.
    return Container(
      decoration: floating(g, radius: 24), padding: const EdgeInsets.all(5),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(builder: (context, box) {
        // On a tablet or a computer the parts narrow a little to be all in view: a mouse wheel cannot reach a
        // part cut off at the side.
        final wide = windowClass(MediaQuery.sizeOf(context).width) != WindowClass.compact;
        final fits = parts.length * (wide ? _tabWidth - 12 : _tabWidth) <= box.maxWidth;
        final inView = (box.maxWidth / _tabWidth).floor().clamp(2, parts.length) + 0.5;
        width = fits ? box.maxWidth / parts.length : box.maxWidth / inView;
        final row = Row(children: [
          for (final (part, label) in parts) Pressable(
            radius: 19, selected: part == widget.current, onTap: () => widget.onSelect(part),
            child: Container(
              width: width, height: 44, alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(color: part == widget.current ? g.brand : null,
                  borderRadius: BorderRadius.circular(19)),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, style: TextStyle(
                  color: part == widget.current ? g.onBrand : g.ink2, fontSize: 15,
                  fontWeight: FontWeight.w700))),
            ),
          ),
        ]);
        // Nothing scrolls when every part fits.
        if (fits) return row;
        // A mouse drags the row too, as a finger does: the web app is also used at phone width.
        return ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false,
              dragDevices: PointerDeviceKind.values.toSet()),
          child: SingleChildScrollView(
            controller: scroll,
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: row,
          ),
        );
      }),
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.patient});
  final Patient patient;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final strings = context.strings;
    final birth = patient.birthDate;
    final rows = <(IconData, String, String)>[
      if (birth != null) (Icons.cake_outlined, patient.birthDateEstimated ? strings.patientBirthDateApprox : strings.birthDateLabel,
          longDate(birth)),
      if (patient.address != null) (Icons.place_outlined, strings.patientAddress, patient.address!),
      if (patient.occupation != null) (Icons.work_outline, strings.occupationLabel, patient.occupation!),
      if (patient.referralSource != null) (Icons.campaign_outlined, strings.patientFieldReferral, patient.referralSource!.label),
      if (patient.notes != null) (Icons.notes_outlined, strings.notesLabel, patient.notes!),
    ];
    return Container(decoration: floating(g), padding: const EdgeInsets.fromLTRB(16, 14, 16, 12), child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(strings.patientDetailsTitle, style: TextStyle(color: g.ink, fontSize: 17, fontWeight: FontWeight.w700))),
        const SizedBox(height: 4),
        if (rows.isEmpty) Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(strings.patientNoDetails, style: TextStyle(color: g.ink2)),
        ),
        for (final (icon, label, value) in rows) Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: g.brandStrong, size: 20),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(color: g.ink2, fontSize: 13)),
              Text(value, style: TextStyle(fontSize: 15, color: g.ink)),
            ])),
          ]),
        ),
      ],
    ));
  }
}
