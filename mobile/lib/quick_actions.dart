import 'package:material_ui/material_ui.dart';

import 'clinic.dart';
import 'expenses_page.dart';
import 'finance.dart';
import 'kit.dart';
import 'patients/patient_form.dart';
import 'patients/search.dart';
import 'theme.dart';
import 'ui.dart';
import 'visits.dart';

/// One of the things a doctor starts from anywhere: a new appointment, a new patient, a payment, a visit, an
/// expense.
/// The home screen's tiles and the raised + button of the bar show the same list, so what a role may start is
/// decided in one place (a secretary never gets the payment).
class QuickAction {
  const QuickAction({required this.icon, required this.label, required this.tone, required this.run,
    this.primary = false});

  final IconData icon;
  final String label;
  final GlassTone tone;
  final VoidCallback run;

  /// The one a press and hold on the + button has chosen from the start: letting go without moving takes it.
  final bool primary;
}

/// The actions the signed-in role may start, in a fixed order. [book] opens the booking page, because the
/// day it books on depends on the screen. [owner] is the screen that shows them: its context opens the pages,
/// and nothing is opened after it has gone.
List<QuickAction> quickActions(State owner, ClinicStore store, VoidCallback book) {
  final strings = owner.context.strings;

  /// Payments and visits belong to a patient, so one is picked first.
  Future<void> withPatient(Future<Object?> Function(BuildContext context, Patient patient) then) async {
    final patient = await open<Patient>(owner.context, PatientSearch(store: store, pick: true));
    if (patient != null && owner.mounted) await then(owner.context, patient);
  }

  return [
    if (store.can('APPOINTMENTS_WRITE')) QuickAction(icon: Icons.event_rounded, label: strings.newAppointment,
        tone: GlassTone.brand, run: book, primary: true),
    if (store.can('PATIENTS_WRITE')) QuickAction(icon: Icons.person_add_alt_1_rounded, label: strings.newPatient,
        tone: GlassTone.ok, run: () => open<void>(owner.context, PatientCreatePage(store: store))),
    if (store.can('FINANCE_WRITE')) QuickAction(icon: Icons.payments_rounded, label: strings.payment,
        tone: GlassTone.warn,
        run: () => withPatient((context, patient) => openPaymentForm(context, store, patient))),
    if (store.can('VISITS_WRITE')) QuickAction(icon: Icons.medical_services_rounded, label: strings.visit,
        tone: GlassTone.brand,
        run: () => withPatient((context, patient) => openVisitForm(context, store, patient))),
    if (store.can('EXPENSES_WRITE')) QuickAction(icon: Icons.receipt_long_rounded, label: strings.expense,
        tone: GlassTone.danger, run: () => openExpenseForm(owner.context, store)),
  ];
}
