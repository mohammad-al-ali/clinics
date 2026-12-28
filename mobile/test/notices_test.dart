import 'package:clinics_mobile/notices.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<BuildContext> pumpHost(WidgetTester tester) async {
  late BuildContext screen;
  await tester.pumpWidget(MaterialApp(
    builder: (context, child) => NoticeHost(child: child!),
    home: Builder(builder: (context) {
      screen = context;
      return const Scaffold();
    }),
  ));
  return screen;
}

void main() {
  testWidgets('a notice leaves after three seconds, one with a button after six', (tester) async {
    final context = await pumpHost(tester);
    var undone = false;
    Notices.of(context).showSnackBar(const SnackBar(content: Text('حُفظ')));
    Notices.of(context).showSnackBar(SnackBar(content: const Text('سُجّل'),
        action: SnackBarAction(label: 'تراجع', onPressed: () => undone = true)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('حُفظ'), findsNothing);
    expect(find.text('سُجّل'), findsOneWidget);
    await tester.tap(find.text('تراجع'));
    await tester.pump();
    expect(undone, isTrue);
    expect(find.text('سُجّل'), findsNothing);
  });

  testWidgets('the same notice is shown once, and only three are kept', (tester) async {
    final context = await pumpHost(tester);
    for (final text in ['أ', 'أ', 'أ']) {
      Notices.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
    await tester.pump();
    expect(find.text('أ'), findsOneWidget);
    for (final text in ['ب', 'ج', 'د']) {
      Notices.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('أ'), findsNothing);
    // The newest is in front, the widest and the highest.
    expect(tester.getTopLeft(find.text('د')).dy, lessThan(tester.getTopLeft(find.text('ب')).dy));
    await tester.pump(const Duration(seconds: 4));
  });
}
