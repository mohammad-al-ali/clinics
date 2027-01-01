// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $ItemsTable extends Items with TableInfo<$ItemsTable, LocalItem> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ItemsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _patientMeta = const VerificationMeta(
    'patient',
  );
  @override
  late final GeneratedColumn<String> patient = GeneratedColumn<String>(
    'patient',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _atMeta = const VerificationMeta('at');
  @override
  late final GeneratedColumn<int> at = GeneratedColumn<int>(
    'at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dayMeta = const VerificationMeta('day');
  @override
  late final GeneratedColumn<String> day = GeneratedColumn<String>(
    'day',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _wordsMeta = const VerificationMeta('words');
  @override
  late final GeneratedColumn<String> words = GeneratedColumn<String>(
    'words',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _reversesMeta = const VerificationMeta(
    'reverses',
  );
  @override
  late final GeneratedColumn<String> reverses = GeneratedColumn<String>(
    'reverses',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _jsonMeta = const VerificationMeta('json');
  @override
  late final GeneratedColumn<String> json = GeneratedColumn<String>(
    'json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    kind,
    id,
    patient,
    at,
    day,
    words,
    reverses,
    json,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'items';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalItem> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('patient')) {
      context.handle(
        _patientMeta,
        patient.isAcceptableOrUnknown(data['patient']!, _patientMeta),
      );
    }
    if (data.containsKey('at')) {
      context.handle(_atMeta, at.isAcceptableOrUnknown(data['at']!, _atMeta));
    }
    if (data.containsKey('day')) {
      context.handle(
        _dayMeta,
        day.isAcceptableOrUnknown(data['day']!, _dayMeta),
      );
    }
    if (data.containsKey('words')) {
      context.handle(
        _wordsMeta,
        words.isAcceptableOrUnknown(data['words']!, _wordsMeta),
      );
    }
    if (data.containsKey('reverses')) {
      context.handle(
        _reversesMeta,
        reverses.isAcceptableOrUnknown(data['reverses']!, _reversesMeta),
      );
    }
    if (data.containsKey('json')) {
      context.handle(
        _jsonMeta,
        json.isAcceptableOrUnknown(data['json']!, _jsonMeta),
      );
    } else if (isInserting) {
      context.missing(_jsonMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {kind, id};
  @override
  LocalItem map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalItem(
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      patient: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}patient'],
      ),
      at: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}at'],
      ),
      day: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}day'],
      ),
      words: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}words'],
      ),
      reverses: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reverses'],
      ),
      json: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}json'],
      )!,
    );
  }

  @override
  $ItemsTable createAlias(String alias) {
    return $ItemsTable(attachedDatabase, alias);
  }
}

class LocalItem extends DataClass implements Insertable<LocalItem> {
  final String kind;
  final String id;
  final String? patient;

  /// The instant the item is ordered by, in microseconds since 1970.
  final int? at;

  /// The clinic's day of an item that has one, YYYY-MM-DD.
  final String? day;

  /// What a search looks in: a patient's folded name and phone.
  final String? words;

  /// Set on a ledger entry that undoes another one.
  final String? reverses;
  final String json;
  const LocalItem({
    required this.kind,
    required this.id,
    this.patient,
    this.at,
    this.day,
    this.words,
    this.reverses,
    required this.json,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['kind'] = Variable<String>(kind);
    map['id'] = Variable<String>(id);
    if (!nullToAbsent || patient != null) {
      map['patient'] = Variable<String>(patient);
    }
    if (!nullToAbsent || at != null) {
      map['at'] = Variable<int>(at);
    }
    if (!nullToAbsent || day != null) {
      map['day'] = Variable<String>(day);
    }
    if (!nullToAbsent || words != null) {
      map['words'] = Variable<String>(words);
    }
    if (!nullToAbsent || reverses != null) {
      map['reverses'] = Variable<String>(reverses);
    }
    map['json'] = Variable<String>(json);
    return map;
  }

  ItemsCompanion toCompanion(bool nullToAbsent) {
    return ItemsCompanion(
      kind: Value(kind),
      id: Value(id),
      patient: patient == null && nullToAbsent
          ? const Value.absent()
          : Value(patient),
      at: at == null && nullToAbsent ? const Value.absent() : Value(at),
      day: day == null && nullToAbsent ? const Value.absent() : Value(day),
      words: words == null && nullToAbsent
          ? const Value.absent()
          : Value(words),
      reverses: reverses == null && nullToAbsent
          ? const Value.absent()
          : Value(reverses),
      json: Value(json),
    );
  }

  factory LocalItem.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalItem(
      kind: serializer.fromJson<String>(json['kind']),
      id: serializer.fromJson<String>(json['id']),
      patient: serializer.fromJson<String?>(json['patient']),
      at: serializer.fromJson<int?>(json['at']),
      day: serializer.fromJson<String?>(json['day']),
      words: serializer.fromJson<String?>(json['words']),
      reverses: serializer.fromJson<String?>(json['reverses']),
      json: serializer.fromJson<String>(json['json']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'kind': serializer.toJson<String>(kind),
      'id': serializer.toJson<String>(id),
      'patient': serializer.toJson<String?>(patient),
      'at': serializer.toJson<int?>(at),
      'day': serializer.toJson<String?>(day),
      'words': serializer.toJson<String?>(words),
      'reverses': serializer.toJson<String?>(reverses),
      'json': serializer.toJson<String>(json),
    };
  }

  LocalItem copyWith({
    String? kind,
    String? id,
    Value<String?> patient = const Value.absent(),
    Value<int?> at = const Value.absent(),
    Value<String?> day = const Value.absent(),
    Value<String?> words = const Value.absent(),
    Value<String?> reverses = const Value.absent(),
    String? json,
  }) => LocalItem(
    kind: kind ?? this.kind,
    id: id ?? this.id,
    patient: patient.present ? patient.value : this.patient,
    at: at.present ? at.value : this.at,
    day: day.present ? day.value : this.day,
    words: words.present ? words.value : this.words,
    reverses: reverses.present ? reverses.value : this.reverses,
    json: json ?? this.json,
  );
  LocalItem copyWithCompanion(ItemsCompanion data) {
    return LocalItem(
      kind: data.kind.present ? data.kind.value : this.kind,
      id: data.id.present ? data.id.value : this.id,
      patient: data.patient.present ? data.patient.value : this.patient,
      at: data.at.present ? data.at.value : this.at,
      day: data.day.present ? data.day.value : this.day,
      words: data.words.present ? data.words.value : this.words,
      reverses: data.reverses.present ? data.reverses.value : this.reverses,
      json: data.json.present ? data.json.value : this.json,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalItem(')
          ..write('kind: $kind, ')
          ..write('id: $id, ')
          ..write('patient: $patient, ')
          ..write('at: $at, ')
          ..write('day: $day, ')
          ..write('words: $words, ')
          ..write('reverses: $reverses, ')
          ..write('json: $json')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(kind, id, patient, at, day, words, reverses, json);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalItem &&
          other.kind == this.kind &&
          other.id == this.id &&
          other.patient == this.patient &&
          other.at == this.at &&
          other.day == this.day &&
          other.words == this.words &&
          other.reverses == this.reverses &&
          other.json == this.json);
}

class ItemsCompanion extends UpdateCompanion<LocalItem> {
  final Value<String> kind;
  final Value<String> id;
  final Value<String?> patient;
  final Value<int?> at;
  final Value<String?> day;
  final Value<String?> words;
  final Value<String?> reverses;
  final Value<String> json;
  final Value<int> rowid;
  const ItemsCompanion({
    this.kind = const Value.absent(),
    this.id = const Value.absent(),
    this.patient = const Value.absent(),
    this.at = const Value.absent(),
    this.day = const Value.absent(),
    this.words = const Value.absent(),
    this.reverses = const Value.absent(),
    this.json = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ItemsCompanion.insert({
    required String kind,
    required String id,
    this.patient = const Value.absent(),
    this.at = const Value.absent(),
    this.day = const Value.absent(),
    this.words = const Value.absent(),
    this.reverses = const Value.absent(),
    required String json,
    this.rowid = const Value.absent(),
  }) : kind = Value(kind),
       id = Value(id),
       json = Value(json);
  static Insertable<LocalItem> custom({
    Expression<String>? kind,
    Expression<String>? id,
    Expression<String>? patient,
    Expression<int>? at,
    Expression<String>? day,
    Expression<String>? words,
    Expression<String>? reverses,
    Expression<String>? json,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (kind != null) 'kind': kind,
      if (id != null) 'id': id,
      if (patient != null) 'patient': patient,
      if (at != null) 'at': at,
      if (day != null) 'day': day,
      if (words != null) 'words': words,
      if (reverses != null) 'reverses': reverses,
      if (json != null) 'json': json,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ItemsCompanion copyWith({
    Value<String>? kind,
    Value<String>? id,
    Value<String?>? patient,
    Value<int?>? at,
    Value<String?>? day,
    Value<String?>? words,
    Value<String?>? reverses,
    Value<String>? json,
    Value<int>? rowid,
  }) {
    return ItemsCompanion(
      kind: kind ?? this.kind,
      id: id ?? this.id,
      patient: patient ?? this.patient,
      at: at ?? this.at,
      day: day ?? this.day,
      words: words ?? this.words,
      reverses: reverses ?? this.reverses,
      json: json ?? this.json,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (patient.present) {
      map['patient'] = Variable<String>(patient.value);
    }
    if (at.present) {
      map['at'] = Variable<int>(at.value);
    }
    if (day.present) {
      map['day'] = Variable<String>(day.value);
    }
    if (words.present) {
      map['words'] = Variable<String>(words.value);
    }
    if (reverses.present) {
      map['reverses'] = Variable<String>(reverses.value);
    }
    if (json.present) {
      map['json'] = Variable<String>(json.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ItemsCompanion(')
          ..write('kind: $kind, ')
          ..write('id: $id, ')
          ..write('patient: $patient, ')
          ..write('at: $at, ')
          ..write('day: $day, ')
          ..write('words: $words, ')
          ..write('reverses: $reverses, ')
          ..write('json: $json, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $FactsTable extends Facts with TableInfo<$FactsTable, LocalFact> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $FactsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [name, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'facts';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalFact> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {name};
  @override
  LocalFact map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalFact(
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $FactsTable createAlias(String alias) {
    return $FactsTable(attachedDatabase, alias);
  }
}

class LocalFact extends DataClass implements Insertable<LocalFact> {
  final String name;
  final String value;
  const LocalFact({required this.name, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['name'] = Variable<String>(name);
    map['value'] = Variable<String>(value);
    return map;
  }

  FactsCompanion toCompanion(bool nullToAbsent) {
    return FactsCompanion(name: Value(name), value: Value(value));
  }

  factory LocalFact.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalFact(
      name: serializer.fromJson<String>(json['name']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'name': serializer.toJson<String>(name),
      'value': serializer.toJson<String>(value),
    };
  }

  LocalFact copyWith({String? name, String? value}) =>
      LocalFact(name: name ?? this.name, value: value ?? this.value);
  LocalFact copyWithCompanion(FactsCompanion data) {
    return LocalFact(
      name: data.name.present ? data.name.value : this.name,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalFact(')
          ..write('name: $name, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(name, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalFact &&
          other.name == this.name &&
          other.value == this.value);
}

class FactsCompanion extends UpdateCompanion<LocalFact> {
  final Value<String> name;
  final Value<String> value;
  final Value<int> rowid;
  const FactsCompanion({
    this.name = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  FactsCompanion.insert({
    required String name,
    required String value,
    this.rowid = const Value.absent(),
  }) : name = Value(name),
       value = Value(value);
  static Insertable<LocalFact> custom({
    Expression<String>? name,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (name != null) 'name': name,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  FactsCompanion copyWith({
    Value<String>? name,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return FactsCompanion(
      name: name ?? this.name,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('FactsCompanion(')
          ..write('name: $name, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $OutboxTable extends Outbox with TableInfo<$OutboxTable, QueuedChange> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $OutboxTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _seqMeta = const VerificationMeta('seq');
  @override
  late final GeneratedColumn<int> seq = GeneratedColumn<int>(
    'seq',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _methodMeta = const VerificationMeta('method');
  @override
  late final GeneratedColumn<String> method = GeneratedColumn<String>(
    'method',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pathMeta = const VerificationMeta('path');
  @override
  late final GeneratedColumn<String> path = GeneratedColumn<String>(
    'path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _effectsMeta = const VerificationMeta(
    'effects',
  );
  @override
  late final GeneratedColumn<String> effects = GeneratedColumn<String>(
    'effects',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _whatMeta = const VerificationMeta('what');
  @override
  late final GeneratedColumn<String> what = GeneratedColumn<String>(
    'what',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _whoMeta = const VerificationMeta('who');
  @override
  late final GeneratedColumn<String> who = GeneratedColumn<String>(
    'who',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _refusedMeta = const VerificationMeta(
    'refused',
  );
  @override
  late final GeneratedColumn<String> refused = GeneratedColumn<String>(
    'refused',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    seq,
    method,
    path,
    body,
    key,
    effects,
    what,
    who,
    refused,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'outbox';
  @override
  VerificationContext validateIntegrity(
    Insertable<QueuedChange> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('seq')) {
      context.handle(
        _seqMeta,
        seq.isAcceptableOrUnknown(data['seq']!, _seqMeta),
      );
    }
    if (data.containsKey('method')) {
      context.handle(
        _methodMeta,
        method.isAcceptableOrUnknown(data['method']!, _methodMeta),
      );
    } else if (isInserting) {
      context.missing(_methodMeta);
    }
    if (data.containsKey('path')) {
      context.handle(
        _pathMeta,
        path.isAcceptableOrUnknown(data['path']!, _pathMeta),
      );
    } else if (isInserting) {
      context.missing(_pathMeta);
    }
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyMeta);
    }
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    }
    if (data.containsKey('effects')) {
      context.handle(
        _effectsMeta,
        effects.isAcceptableOrUnknown(data['effects']!, _effectsMeta),
      );
    } else if (isInserting) {
      context.missing(_effectsMeta);
    }
    if (data.containsKey('what')) {
      context.handle(
        _whatMeta,
        what.isAcceptableOrUnknown(data['what']!, _whatMeta),
      );
    } else if (isInserting) {
      context.missing(_whatMeta);
    }
    if (data.containsKey('who')) {
      context.handle(
        _whoMeta,
        who.isAcceptableOrUnknown(data['who']!, _whoMeta),
      );
    }
    if (data.containsKey('refused')) {
      context.handle(
        _refusedMeta,
        refused.isAcceptableOrUnknown(data['refused']!, _refusedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {seq};
  @override
  QueuedChange map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return QueuedChange(
      seq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}seq'],
      )!,
      method: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}method'],
      )!,
      path: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}path'],
      )!,
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      )!,
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      ),
      effects: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}effects'],
      )!,
      what: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}what'],
      )!,
      who: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}who'],
      ),
      refused: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}refused'],
      ),
    );
  }

  @override
  $OutboxTable createAlias(String alias) {
    return $OutboxTable(attachedDatabase, alias);
  }
}

class QueuedChange extends DataClass implements Insertable<QueuedChange> {
  final int seq;
  final String method;
  final String path;
  final String body;

  /// The Idempotency-Key, for a change that creates something.
  final String? key;

  /// What the change did to the copy: a JSON list of kind, id, before, and after.
  final String effects;

  /// What the list of refused changes calls it, and the patient it is about.
  final String what;
  final String? who;

  /// Null while it waits; else the code the server refused it with.
  final String? refused;
  const QueuedChange({
    required this.seq,
    required this.method,
    required this.path,
    required this.body,
    this.key,
    required this.effects,
    required this.what,
    this.who,
    this.refused,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['seq'] = Variable<int>(seq);
    map['method'] = Variable<String>(method);
    map['path'] = Variable<String>(path);
    map['body'] = Variable<String>(body);
    if (!nullToAbsent || key != null) {
      map['key'] = Variable<String>(key);
    }
    map['effects'] = Variable<String>(effects);
    map['what'] = Variable<String>(what);
    if (!nullToAbsent || who != null) {
      map['who'] = Variable<String>(who);
    }
    if (!nullToAbsent || refused != null) {
      map['refused'] = Variable<String>(refused);
    }
    return map;
  }

  OutboxCompanion toCompanion(bool nullToAbsent) {
    return OutboxCompanion(
      seq: Value(seq),
      method: Value(method),
      path: Value(path),
      body: Value(body),
      key: key == null && nullToAbsent ? const Value.absent() : Value(key),
      effects: Value(effects),
      what: Value(what),
      who: who == null && nullToAbsent ? const Value.absent() : Value(who),
      refused: refused == null && nullToAbsent
          ? const Value.absent()
          : Value(refused),
    );
  }

  factory QueuedChange.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return QueuedChange(
      seq: serializer.fromJson<int>(json['seq']),
      method: serializer.fromJson<String>(json['method']),
      path: serializer.fromJson<String>(json['path']),
      body: serializer.fromJson<String>(json['body']),
      key: serializer.fromJson<String?>(json['key']),
      effects: serializer.fromJson<String>(json['effects']),
      what: serializer.fromJson<String>(json['what']),
      who: serializer.fromJson<String?>(json['who']),
      refused: serializer.fromJson<String?>(json['refused']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'seq': serializer.toJson<int>(seq),
      'method': serializer.toJson<String>(method),
      'path': serializer.toJson<String>(path),
      'body': serializer.toJson<String>(body),
      'key': serializer.toJson<String?>(key),
      'effects': serializer.toJson<String>(effects),
      'what': serializer.toJson<String>(what),
      'who': serializer.toJson<String?>(who),
      'refused': serializer.toJson<String?>(refused),
    };
  }

  QueuedChange copyWith({
    int? seq,
    String? method,
    String? path,
    String? body,
    Value<String?> key = const Value.absent(),
    String? effects,
    String? what,
    Value<String?> who = const Value.absent(),
    Value<String?> refused = const Value.absent(),
  }) => QueuedChange(
    seq: seq ?? this.seq,
    method: method ?? this.method,
    path: path ?? this.path,
    body: body ?? this.body,
    key: key.present ? key.value : this.key,
    effects: effects ?? this.effects,
    what: what ?? this.what,
    who: who.present ? who.value : this.who,
    refused: refused.present ? refused.value : this.refused,
  );
  QueuedChange copyWithCompanion(OutboxCompanion data) {
    return QueuedChange(
      seq: data.seq.present ? data.seq.value : this.seq,
      method: data.method.present ? data.method.value : this.method,
      path: data.path.present ? data.path.value : this.path,
      body: data.body.present ? data.body.value : this.body,
      key: data.key.present ? data.key.value : this.key,
      effects: data.effects.present ? data.effects.value : this.effects,
      what: data.what.present ? data.what.value : this.what,
      who: data.who.present ? data.who.value : this.who,
      refused: data.refused.present ? data.refused.value : this.refused,
    );
  }

  @override
  String toString() {
    return (StringBuffer('QueuedChange(')
          ..write('seq: $seq, ')
          ..write('method: $method, ')
          ..write('path: $path, ')
          ..write('body: $body, ')
          ..write('key: $key, ')
          ..write('effects: $effects, ')
          ..write('what: $what, ')
          ..write('who: $who, ')
          ..write('refused: $refused')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(seq, method, path, body, key, effects, what, who, refused);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is QueuedChange &&
          other.seq == this.seq &&
          other.method == this.method &&
          other.path == this.path &&
          other.body == this.body &&
          other.key == this.key &&
          other.effects == this.effects &&
          other.what == this.what &&
          other.who == this.who &&
          other.refused == this.refused);
}

class OutboxCompanion extends UpdateCompanion<QueuedChange> {
  final Value<int> seq;
  final Value<String> method;
  final Value<String> path;
  final Value<String> body;
  final Value<String?> key;
  final Value<String> effects;
  final Value<String> what;
  final Value<String?> who;
  final Value<String?> refused;
  const OutboxCompanion({
    this.seq = const Value.absent(),
    this.method = const Value.absent(),
    this.path = const Value.absent(),
    this.body = const Value.absent(),
    this.key = const Value.absent(),
    this.effects = const Value.absent(),
    this.what = const Value.absent(),
    this.who = const Value.absent(),
    this.refused = const Value.absent(),
  });
  OutboxCompanion.insert({
    this.seq = const Value.absent(),
    required String method,
    required String path,
    required String body,
    this.key = const Value.absent(),
    required String effects,
    required String what,
    this.who = const Value.absent(),
    this.refused = const Value.absent(),
  }) : method = Value(method),
       path = Value(path),
       body = Value(body),
       effects = Value(effects),
       what = Value(what);
  static Insertable<QueuedChange> custom({
    Expression<int>? seq,
    Expression<String>? method,
    Expression<String>? path,
    Expression<String>? body,
    Expression<String>? key,
    Expression<String>? effects,
    Expression<String>? what,
    Expression<String>? who,
    Expression<String>? refused,
  }) {
    return RawValuesInsertable({
      if (seq != null) 'seq': seq,
      if (method != null) 'method': method,
      if (path != null) 'path': path,
      if (body != null) 'body': body,
      if (key != null) 'key': key,
      if (effects != null) 'effects': effects,
      if (what != null) 'what': what,
      if (who != null) 'who': who,
      if (refused != null) 'refused': refused,
    });
  }

  OutboxCompanion copyWith({
    Value<int>? seq,
    Value<String>? method,
    Value<String>? path,
    Value<String>? body,
    Value<String?>? key,
    Value<String>? effects,
    Value<String>? what,
    Value<String?>? who,
    Value<String?>? refused,
  }) {
    return OutboxCompanion(
      seq: seq ?? this.seq,
      method: method ?? this.method,
      path: path ?? this.path,
      body: body ?? this.body,
      key: key ?? this.key,
      effects: effects ?? this.effects,
      what: what ?? this.what,
      who: who ?? this.who,
      refused: refused ?? this.refused,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (seq.present) {
      map['seq'] = Variable<int>(seq.value);
    }
    if (method.present) {
      map['method'] = Variable<String>(method.value);
    }
    if (path.present) {
      map['path'] = Variable<String>(path.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (effects.present) {
      map['effects'] = Variable<String>(effects.value);
    }
    if (what.present) {
      map['what'] = Variable<String>(what.value);
    }
    if (who.present) {
      map['who'] = Variable<String>(who.value);
    }
    if (refused.present) {
      map['refused'] = Variable<String>(refused.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('OutboxCompanion(')
          ..write('seq: $seq, ')
          ..write('method: $method, ')
          ..write('path: $path, ')
          ..write('body: $body, ')
          ..write('key: $key, ')
          ..write('effects: $effects, ')
          ..write('what: $what, ')
          ..write('who: $who, ')
          ..write('refused: $refused')
          ..write(')'))
        .toString();
  }
}

abstract class _$LocalDatabase extends GeneratedDatabase {
  _$LocalDatabase(QueryExecutor e) : super(e);
  $LocalDatabaseManager get managers => $LocalDatabaseManager(this);
  late final $ItemsTable items = $ItemsTable(this);
  late final $FactsTable facts = $FactsTable(this);
  late final $OutboxTable outbox = $OutboxTable(this);
  late final Index itemsPatient = Index(
    'items_patient',
    'CREATE INDEX items_patient ON items (kind, patient)',
  );
  late final Index itemsAt = Index(
    'items_at',
    'CREATE INDEX items_at ON items (kind, at)',
  );
  late final Index itemsDay = Index(
    'items_day',
    'CREATE INDEX items_day ON items (kind, day)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    items,
    facts,
    outbox,
    itemsPatient,
    itemsAt,
    itemsDay,
  ];
}

typedef $$ItemsTableCreateCompanionBuilder =
    ItemsCompanion Function({
      required String kind,
      required String id,
      Value<String?> patient,
      Value<int?> at,
      Value<String?> day,
      Value<String?> words,
      Value<String?> reverses,
      required String json,
      Value<int> rowid,
    });
typedef $$ItemsTableUpdateCompanionBuilder =
    ItemsCompanion Function({
      Value<String> kind,
      Value<String> id,
      Value<String?> patient,
      Value<int?> at,
      Value<String?> day,
      Value<String?> words,
      Value<String?> reverses,
      Value<String> json,
      Value<int> rowid,
    });

class $$ItemsTableFilterComposer
    extends Composer<_$LocalDatabase, $ItemsTable> {
  $$ItemsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get patient => $composableBuilder(
    column: $table.patient,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get at => $composableBuilder(
    column: $table.at,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get words => $composableBuilder(
    column: $table.words,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get reverses => $composableBuilder(
    column: $table.reverses,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get json => $composableBuilder(
    column: $table.json,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ItemsTableOrderingComposer
    extends Composer<_$LocalDatabase, $ItemsTable> {
  $$ItemsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get patient => $composableBuilder(
    column: $table.patient,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get at => $composableBuilder(
    column: $table.at,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get words => $composableBuilder(
    column: $table.words,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get reverses => $composableBuilder(
    column: $table.reverses,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get json => $composableBuilder(
    column: $table.json,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ItemsTableAnnotationComposer
    extends Composer<_$LocalDatabase, $ItemsTable> {
  $$ItemsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get patient =>
      $composableBuilder(column: $table.patient, builder: (column) => column);

  GeneratedColumn<int> get at =>
      $composableBuilder(column: $table.at, builder: (column) => column);

  GeneratedColumn<String> get day =>
      $composableBuilder(column: $table.day, builder: (column) => column);

  GeneratedColumn<String> get words =>
      $composableBuilder(column: $table.words, builder: (column) => column);

  GeneratedColumn<String> get reverses =>
      $composableBuilder(column: $table.reverses, builder: (column) => column);

  GeneratedColumn<String> get json =>
      $composableBuilder(column: $table.json, builder: (column) => column);
}

class $$ItemsTableTableManager
    extends
        RootTableManager<
          _$LocalDatabase,
          $ItemsTable,
          LocalItem,
          $$ItemsTableFilterComposer,
          $$ItemsTableOrderingComposer,
          $$ItemsTableAnnotationComposer,
          $$ItemsTableCreateCompanionBuilder,
          $$ItemsTableUpdateCompanionBuilder,
          (LocalItem, BaseReferences<_$LocalDatabase, $ItemsTable, LocalItem>),
          LocalItem,
          PrefetchHooks Function()
        > {
  $$ItemsTableTableManager(_$LocalDatabase db, $ItemsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ItemsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ItemsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ItemsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> kind = const Value.absent(),
                Value<String> id = const Value.absent(),
                Value<String?> patient = const Value.absent(),
                Value<int?> at = const Value.absent(),
                Value<String?> day = const Value.absent(),
                Value<String?> words = const Value.absent(),
                Value<String?> reverses = const Value.absent(),
                Value<String> json = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ItemsCompanion(
                kind: kind,
                id: id,
                patient: patient,
                at: at,
                day: day,
                words: words,
                reverses: reverses,
                json: json,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String kind,
                required String id,
                Value<String?> patient = const Value.absent(),
                Value<int?> at = const Value.absent(),
                Value<String?> day = const Value.absent(),
                Value<String?> words = const Value.absent(),
                Value<String?> reverses = const Value.absent(),
                required String json,
                Value<int> rowid = const Value.absent(),
              }) => ItemsCompanion.insert(
                kind: kind,
                id: id,
                patient: patient,
                at: at,
                day: day,
                words: words,
                reverses: reverses,
                json: json,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ItemsTable, LocalItem>(table),
                  BaseReferences<_$LocalDatabase, $ItemsTable, LocalItem>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ItemsTableProcessedTableManager =
    ProcessedTableManager<
      _$LocalDatabase,
      $ItemsTable,
      LocalItem,
      $$ItemsTableFilterComposer,
      $$ItemsTableOrderingComposer,
      $$ItemsTableAnnotationComposer,
      $$ItemsTableCreateCompanionBuilder,
      $$ItemsTableUpdateCompanionBuilder,
      (LocalItem, BaseReferences<_$LocalDatabase, $ItemsTable, LocalItem>),
      LocalItem,
      PrefetchHooks Function()
    >;
typedef $$FactsTableCreateCompanionBuilder =
    FactsCompanion Function({
      required String name,
      required String value,
      Value<int> rowid,
    });
typedef $$FactsTableUpdateCompanionBuilder =
    FactsCompanion Function({
      Value<String> name,
      Value<String> value,
      Value<int> rowid,
    });

class $$FactsTableFilterComposer
    extends Composer<_$LocalDatabase, $FactsTable> {
  $$FactsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$FactsTableOrderingComposer
    extends Composer<_$LocalDatabase, $FactsTable> {
  $$FactsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$FactsTableAnnotationComposer
    extends Composer<_$LocalDatabase, $FactsTable> {
  $$FactsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$FactsTableTableManager
    extends
        RootTableManager<
          _$LocalDatabase,
          $FactsTable,
          LocalFact,
          $$FactsTableFilterComposer,
          $$FactsTableOrderingComposer,
          $$FactsTableAnnotationComposer,
          $$FactsTableCreateCompanionBuilder,
          $$FactsTableUpdateCompanionBuilder,
          (LocalFact, BaseReferences<_$LocalDatabase, $FactsTable, LocalFact>),
          LocalFact,
          PrefetchHooks Function()
        > {
  $$FactsTableTableManager(_$LocalDatabase db, $FactsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$FactsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$FactsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$FactsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> name = const Value.absent(),
                Value<String> value = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => FactsCompanion(name: name, value: value, rowid: rowid),
          createCompanionCallback:
              ({
                required String name,
                required String value,
                Value<int> rowid = const Value.absent(),
              }) =>
                  FactsCompanion.insert(name: name, value: value, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$FactsTable, LocalFact>(table),
                  BaseReferences<_$LocalDatabase, $FactsTable, LocalFact>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$FactsTableProcessedTableManager =
    ProcessedTableManager<
      _$LocalDatabase,
      $FactsTable,
      LocalFact,
      $$FactsTableFilterComposer,
      $$FactsTableOrderingComposer,
      $$FactsTableAnnotationComposer,
      $$FactsTableCreateCompanionBuilder,
      $$FactsTableUpdateCompanionBuilder,
      (LocalFact, BaseReferences<_$LocalDatabase, $FactsTable, LocalFact>),
      LocalFact,
      PrefetchHooks Function()
    >;
typedef $$OutboxTableCreateCompanionBuilder =
    OutboxCompanion Function({
      Value<int> seq,
      required String method,
      required String path,
      required String body,
      Value<String?> key,
      required String effects,
      required String what,
      Value<String?> who,
      Value<String?> refused,
    });
typedef $$OutboxTableUpdateCompanionBuilder =
    OutboxCompanion Function({
      Value<int> seq,
      Value<String> method,
      Value<String> path,
      Value<String> body,
      Value<String?> key,
      Value<String> effects,
      Value<String> what,
      Value<String?> who,
      Value<String?> refused,
    });

class $$OutboxTableFilterComposer
    extends Composer<_$LocalDatabase, $OutboxTable> {
  $$OutboxTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get seq => $composableBuilder(
    column: $table.seq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get method => $composableBuilder(
    column: $table.method,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get path => $composableBuilder(
    column: $table.path,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get effects => $composableBuilder(
    column: $table.effects,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get what => $composableBuilder(
    column: $table.what,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get who => $composableBuilder(
    column: $table.who,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get refused => $composableBuilder(
    column: $table.refused,
    builder: (column) => ColumnFilters(column),
  );
}

class $$OutboxTableOrderingComposer
    extends Composer<_$LocalDatabase, $OutboxTable> {
  $$OutboxTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get seq => $composableBuilder(
    column: $table.seq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get method => $composableBuilder(
    column: $table.method,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get path => $composableBuilder(
    column: $table.path,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get effects => $composableBuilder(
    column: $table.effects,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get what => $composableBuilder(
    column: $table.what,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get who => $composableBuilder(
    column: $table.who,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get refused => $composableBuilder(
    column: $table.refused,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$OutboxTableAnnotationComposer
    extends Composer<_$LocalDatabase, $OutboxTable> {
  $$OutboxTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get seq =>
      $composableBuilder(column: $table.seq, builder: (column) => column);

  GeneratedColumn<String> get method =>
      $composableBuilder(column: $table.method, builder: (column) => column);

  GeneratedColumn<String> get path =>
      $composableBuilder(column: $table.path, builder: (column) => column);

  GeneratedColumn<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => column);

  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get effects =>
      $composableBuilder(column: $table.effects, builder: (column) => column);

  GeneratedColumn<String> get what =>
      $composableBuilder(column: $table.what, builder: (column) => column);

  GeneratedColumn<String> get who =>
      $composableBuilder(column: $table.who, builder: (column) => column);

  GeneratedColumn<String> get refused =>
      $composableBuilder(column: $table.refused, builder: (column) => column);
}

class $$OutboxTableTableManager
    extends
        RootTableManager<
          _$LocalDatabase,
          $OutboxTable,
          QueuedChange,
          $$OutboxTableFilterComposer,
          $$OutboxTableOrderingComposer,
          $$OutboxTableAnnotationComposer,
          $$OutboxTableCreateCompanionBuilder,
          $$OutboxTableUpdateCompanionBuilder,
          (
            QueuedChange,
            BaseReferences<_$LocalDatabase, $OutboxTable, QueuedChange>,
          ),
          QueuedChange,
          PrefetchHooks Function()
        > {
  $$OutboxTableTableManager(_$LocalDatabase db, $OutboxTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$OutboxTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$OutboxTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$OutboxTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> seq = const Value.absent(),
                Value<String> method = const Value.absent(),
                Value<String> path = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<String?> key = const Value.absent(),
                Value<String> effects = const Value.absent(),
                Value<String> what = const Value.absent(),
                Value<String?> who = const Value.absent(),
                Value<String?> refused = const Value.absent(),
              }) => OutboxCompanion(
                seq: seq,
                method: method,
                path: path,
                body: body,
                key: key,
                effects: effects,
                what: what,
                who: who,
                refused: refused,
              ),
          createCompanionCallback:
              ({
                Value<int> seq = const Value.absent(),
                required String method,
                required String path,
                required String body,
                Value<String?> key = const Value.absent(),
                required String effects,
                required String what,
                Value<String?> who = const Value.absent(),
                Value<String?> refused = const Value.absent(),
              }) => OutboxCompanion.insert(
                seq: seq,
                method: method,
                path: path,
                body: body,
                key: key,
                effects: effects,
                what: what,
                who: who,
                refused: refused,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$OutboxTable, QueuedChange>(table),
                  BaseReferences<_$LocalDatabase, $OutboxTable, QueuedChange>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$OutboxTableProcessedTableManager =
    ProcessedTableManager<
      _$LocalDatabase,
      $OutboxTable,
      QueuedChange,
      $$OutboxTableFilterComposer,
      $$OutboxTableOrderingComposer,
      $$OutboxTableAnnotationComposer,
      $$OutboxTableCreateCompanionBuilder,
      $$OutboxTableUpdateCompanionBuilder,
      (
        QueuedChange,
        BaseReferences<_$LocalDatabase, $OutboxTable, QueuedChange>,
      ),
      QueuedChange,
      PrefetchHooks Function()
    >;

class $LocalDatabaseManager {
  final _$LocalDatabase _db;
  $LocalDatabaseManager(this._db);
  $$ItemsTableTableManager get items =>
      $$ItemsTableTableManager(_db, _db.items);
  $$FactsTableTableManager get facts =>
      $$FactsTableTableManager(_db, _db.facts);
  $$OutboxTableTableManager get outbox =>
      $$OutboxTableTableManager(_db, _db.outbox);
}
