// What a phone can change without the server (OFFLINE_SYNC.md). Each change is one request the server already takes, with
// ids chosen here, and what it does to the phone's copy meanwhile.
import 'dart:convert';

/// One item of the copy before and after a change; a null side means it was not there, or is gone.
class Effect {
  const Effect(this.kind, this.id, this.before, this.after);

  factory Effect.fromJson(Map<dynamic, dynamic> json) => Effect(json['kind'] as String, json['id'] as String,
      (json['before'] as Map?)?.cast<String, dynamic>(), (json['after'] as Map?)?.cast<String, dynamic>());

  final String kind;
  final String id;
  final Map<String, dynamic>? before;
  final Map<String, dynamic>? after;

  Map<String, Object?> toJson() => {'kind': kind, 'id': id, 'before': before, 'after': after};

  static List<Effect> decode(String text) => [for (final each in jsonDecode(text) as List) Effect.fromJson(each as Map)];
  static String encode(List<Effect> effects) => jsonEncode([for (final each in effects) each.toJson()]);
}

/// What the list of refused changes calls a change.
enum ChangeKind { patient, patientEdit, booking, status, schedule, payment, charge, visit, medical, tooth, plan, prescription }

class Change {
  const Change(this.what, this.method, this.path, this.body, this.effects, {this.key, this.who});

  final ChangeKind what;
  final String method;
  final String path;
  final Map<String, Object?> body;
  final List<Effect> effects;

  /// The Idempotency-Key of a change that creates something, so it may be sent again.
  final String? key;

  /// The patient's name, for the list.
  final String? who;

  Map<String, String> get headers => {'Idempotency-Key': ?key};

  /// The ids of what this change creates.
  Iterable<String> get created => [for (final each in effects) if (each.before == null) each.id];
}
