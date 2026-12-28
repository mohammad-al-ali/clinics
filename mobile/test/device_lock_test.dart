import 'package:clinics_mobile/device_lock.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('asks for the code once the device was left longer than chosen', () async {
    var now = DateTime(2026, 1, 1, 9);
    String? file;
    DeviceLock open() => DeviceLock(() async => file, (text) async => file = text, now: () => now);
    final lock = open();
    await lock.load();
    expect(lock.minutes, 15);
    await lock.keepIdentifier('0933000000');
    await lock.signedIn(hasPlan: true);
    now = now.add(const Duration(minutes: 14));
    expect(lock.lapsed, isFalse);
    now = now.add(const Duration(minutes: 2));
    expect(lock.lapsed, isTrue);
    // The same after the app was closed, and the number is still there.
    final again = open();
    await again.load();
    expect(again.lapsed, isTrue);
    expect(again.identifier, '0933000000');
    expect(again.hasPlan, isTrue);
    // At every opening keeps no number; the month is left to the server.
    await again.choose(0);
    expect(again.identifier, isNull);
    await again.choose(43200);
    now = now.add(const Duration(days: 3));
    expect(again.lapsed, isFalse);
  });
}
