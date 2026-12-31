import 'dart:typed_data';

/// What the clinic prints around a prescription, a receipt, and a statement (D112). Patients are meant to read all of it.
/// A field that is null is not printed.
class Letterhead {
  const Letterhead({this.doctorName, this.credentials, this.licenseNumber, this.phone, this.address, this.workingHours,
    this.footer, this.logoId, this.version = 0});

  factory Letterhead.fromJson(Map json) => Letterhead(
    doctorName: json['doctorName'] as String?,
    credentials: json['credentials'] as String?,
    licenseNumber: json['licenseNumber'] as String?,
    phone: json['phone'] as String?,
    address: json['address'] as String?,
    workingHours: json['workingHours'] as String?,
    footer: json['footer'] as String?,
    logoId: json['logoId'] as String?,
    version: json['version'] as int,
  );

  final String? doctorName;

  /// Specialty and degrees.
  final String? credentials;
  final String? licenseNumber;
  final String? phone;
  final String? address;
  final String? workingHours;

  /// A line at the bottom of prescriptions.
  final String? footer;

  /// Null without a logo; new for every picture.
  final String? logoId;
  final int version;

  /// The fields to save; the logo is saved apart from them.
  Map<String, Object?> toJson() => {
    'doctorName': ?doctorName, 'credentials': ?credentials, 'licenseNumber': ?licenseNumber, 'phone': ?phone,
    'address': ?address, 'workingHours': ?workingHours, 'footer': ?footer, 'version': version,
  };

  Letterhead withLogo(String? logoId, {int? version}) => Letterhead(doctorName: doctorName, credentials: credentials,
      licenseNumber: licenseNumber, phone: phone, address: address, workingHours: workingHours, footer: footer,
      logoId: logoId, version: version ?? this.version);
}

/// A letterhead with its picture, ready to draw.
typedef PrintedHead = ({Letterhead details, Uint8List? logo});
