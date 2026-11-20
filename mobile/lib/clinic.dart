import 'dart:async';

class Patient {
  const Patient(this.id, this.name, this.phone, {this.version = 0});

  final String id;
  final String name;
  final String phone;
  final int version;

  factory Patient.fromJson(Map input) => Patient(
      input['id'] as String, input['name'] as String, input['phone'] as String,
      version: input['version'] as int);
}

class Arrival {
  const Arrival(this.patient, this.at);

  final Patient patient;
  final DateTime at;
}

abstract interface class ClinicStore {
  FutureOr<List<Arrival>> today(DateTime day);
  FutureOr<List<Patient>> search(String query, {int page = 0});
  FutureOr<Patient> getPatient(String id);
  FutureOr<Patient> updatePatient(Patient patient, String name, String phone);
  FutureOr<Patient> createPatient(String name, String phone);
  FutureOr<Arrival> book(DateTime at, {Patient? patient, String? name, String? phone});
}

class DemoClinicStore implements ClinicStore {
  DemoClinicStore(DateTime day) {
    _arrivals.addAll([
      Arrival(_patients[0], DateTime(day.year, day.month, day.day, 9, 30)),
      Arrival(_patients[2], DateTime(day.year, day.month, day.day, 11)),
    ]);
  }

  final _patients = <Patient>[
    const Patient('1', 'نور سالم', '000-000-0101'),
    const Patient('2', 'نور سالم', '000-000-0202'),
    const Patient('3', 'عمر عادل', '000-000-0303'),
  ];
  final _arrivals = <Arrival>[];

  @override
  List<Arrival> today(DateTime day) => _arrivals
      .where((arrival) =>
          arrival.at.year == day.year &&
          arrival.at.month == day.month &&
          arrival.at.day == day.day)
      .toList()
    ..sort((a, b) => a.at.compareTo(b.at));

  @override
  List<Patient> search(String query, {int page = 0}) {
    final term = query.trim();
    final digits = _digits(term);
    return _patients.where((patient) {
      return patient.name.contains(term) ||
          (digits.isNotEmpty &&
              RegExp(r'^[\d٠-٩۰-۹\s()+-]+$').hasMatch(term) &&
              _digits(patient.phone).contains(digits));
    }).skip(page * 20).take(20).toList();
  }

  @override
  Patient getPatient(String id) => _patients.firstWhere((patient) => patient.id == id);

  @override
  Patient updatePatient(Patient patient, String name, String phone) {
    final updated = Patient(patient.id, name.trim(), phone.trim(), version: patient.version + 1);
    _patients[_patients.indexWhere((item) => item.id == patient.id)] = updated;
    for (int index = 0; index < _arrivals.length; index++) {
      if (_arrivals[index].patient.id == patient.id) {
        _arrivals[index] = Arrival(updated, _arrivals[index].at);
      }
    }
    return updated;
  }

  @override
  Patient createPatient(String name, String phone) {
    if (name.trim().isEmpty || phone.trim().isEmpty) throw ArgumentError('A name and phone are required.');
    final patient = Patient('${_patients.length + 1}', name.trim(), phone.trim());
    _patients.add(patient);
    return patient;
  }

  String _digits(String text) {
    final result = StringBuffer();
    for (final code in text.codeUnits) {
      if (code >= 48 && code <= 57) result.writeCharCode(code);
      if (code >= 0x660 && code <= 0x669) result.write(code - 0x660);
      if (code >= 0x6f0 && code <= 0x6f9) result.write(code - 0x6f0);
    }
    return result.toString();
  }

  @override
  Arrival book(DateTime at, {Patient? patient, String? name, String? phone}) {
    final cleanName = name?.trim() ?? '';
    final cleanPhone = phone?.trim() ?? '';
    if (patient == null && (cleanName.isEmpty || cleanPhone.isEmpty)) {
      throw ArgumentError('A name and phone are required.');
    }
    final selected = patient ??
        Patient('${_patients.length + 1}', cleanName, cleanPhone);
    final arrival = Arrival(selected, at);
    if (patient == null) _patients.add(selected);
    _arrivals.add(arrival);
    return arrival;
  }
}
