import 'dart:io';

import 'package:clinics_mobile/assistant/assistant_models.dart';
import 'package:clinics_mobile/codes.dart';
import 'package:clinics_mobile/main.dart';
import 'package:flutter_test/flutter_test.dart';

/// Reads an enum from the authoritative contract, so adding a screen on the server without a
/// client destination (or the reverse) fails here.
List<String> contractEnum(String yaml, String schema) {
  final match = RegExp('    $schema:\\n(?:      [^\\n]*\\n)*?      enum: \\[([^\\]]+)\\]').firstMatch(yaml);
  expect(match, isNotNull, reason: '$schema not found in openapi.yaml');
  return match!.group(1)!.split(',').map((value) => value.trim()).toList();
}

void main() {
  final yaml = File('../backend/openapi.yaml').readAsStringSync().replaceAll('\r\n', '\n');

  test('every assistant screen in the contract has a client destination', () {
    final screens = contractEnum(yaml, 'AssistantScreen');
    expect([for (final screen in AssistantScreen.values) screen.wire], screens);
    expect(assistantDestinations.keys.toSet(), AssistantScreen.values.toSet());
  });

  test('assistant fields match the contract', () {
    expect([for (final field in AssistantField.values) field.wire], contractEnum(yaml, 'AssistantField'));
  });

  test('patient codes match the contract', () {
    expect([for (final sex in Sex.values) sex.wire], contractEnum(yaml, 'Sex'));
    expect([for (final source in ReferralSource.values) source.wire], contractEnum(yaml, 'ReferralSource'));
  });

  test('appointment codes match the contract', () {
    expect([for (final reason in AppointmentReason.values) reason.wire], contractEnum(yaml, 'AppointmentReason'));
    final status = RegExp(r'    Appointment:\n(?:      [^\n]*\n|        [^\n]*\n)*?        status: \{type: string, enum: \[([^\]]+)\]\}')
        .firstMatch(yaml);
    expect(status, isNotNull);
    expect([for (final value in ArrivalStatus.values) value.wire],
        status!.group(1)!.split(',').map((value) => value.trim()).toList());
  });

  test('statistics periods match the contract', () {
    final period = RegExp(r'        period: \{type: string, enum: \[([^\]]+)\]').firstMatch(yaml);
    expect([for (final value in StatsPeriod.values) if (value.wire.isNotEmpty) value.wire],
        period!.group(1)!.split(',').map((value) => value.trim()).toList());
  });

  test('money codes match the contract', () {
    expect([for (final value in Currency.values) value.wire], contractEnum(yaml, 'Currency'));
    expect([for (final value in PaymentMethod.values) value.wire], contractEnum(yaml, 'PaymentMethod'));
  });

  test('visit procedures and record sections match the contract', () {
    expect([for (final value in VisitProcedure.values) value.wire], contractEnum(yaml, 'VisitProcedure'));
    final section = RegExp(r'        section: \{type: string, enum: \[([^\]]+)\]').firstMatch(yaml);
    expect([for (final value in RecordSection.values) value.wire],
        section!.group(1)!.split(',').map((value) => value.trim()).toList());
  });

  test('tooth states, their needs-treatment flags, and surfaces match the contract', () {
    expect([for (final state in ToothState.values) state.wire], contractEnum(yaml, 'ToothState'));
    expect([for (final surface in ToothSurface.values) surface.wire], contractEnum(yaml, 'ToothSurface'));
    final needs = RegExp(r'      x-needs-treatment: \[([^\]]+)\]').firstMatch(yaml);
    expect(needs, isNotNull);
    expect([for (final state in ToothState.values) if (state.needsTreatment) state.wire],
        needs!.group(1)!.split(',').map((value) => value.trim()).toList());
  });

  test('medical conditions and their alert levels match the contract', () {
    expect([for (final condition in MedicalCondition.values) condition.wire], contractEnum(yaml, 'MedicalCondition'));
    final block = RegExp(r'      x-alert-levels:\n((?:        [A-Z_]+: [A-Z]+\n)+)').firstMatch(yaml);
    expect(block, isNotNull);
    final levels = {
      for (final line in block!.group(1)!.trim().split('\n'))
        line.split(':')[0].trim(): line.split(':')[1].trim(),
    };
    expect(levels, {for (final condition in MedicalCondition.values) condition.wire: condition.level.name.toUpperCase()});

    List<String> list(String key) => RegExp('      $key: \\[([^\\]]+)\\]').firstMatch(yaml)!.group(1)!.split(',')
        .map((value) => value.trim()).toList();
    expect([for (final condition in MedicalCondition.values) if (condition.derivedOnly) condition.wire], list('x-derived-only'));
    expect([for (final condition in MedicalCondition.values) if (condition.sensitive) condition.wire].toSet(),
        list('x-sensitive').toSet());
  });
}
