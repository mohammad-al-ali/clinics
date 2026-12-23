import 'dart:async';
import 'dart:io';

import 'package:clinics_mobile/clinic.dart';
import 'package:clinics_mobile/floating.dart' show PillButton;
import 'package:clinics_mobile/main.dart';
import 'package:clinics_mobile/update_download.dart';
import 'package:clinics_mobile/update_download_native.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// The "APK": ten bytes. The fake phone calls a file good only when it holds exactly these.
final content = List<int>.generate(10, (i) => i + 1);
final good = 'a' * 64;
final address = Uri.parse('https://github.com/owner/repo/releases/download/clinics-20/clinics.apk');

UpdateOffer offer() => UpdateOffer(build: 20, versionName: '0.2.0', apkUrl: address, sha256: good, sizeBytes: 10);

/// A folder that lasts for the test. Only synchronous file calls, which also work under a widget test's clock.
Directory temporary() {
  final folder = Directory.systemTemp.createTempSync('clinics-update');
  addTearDown(() => folder.deleteSync(recursive: true));
  return folder;
}

class FakePhone implements UpdatePlatform {
  FakePhone(this.folder);

  final Directory folder;
  bool allowed = true;
  int settingsOpened = 0;

  /// What each call of the installer was handed.
  final installed = <List<int>>[];

  @override
  Future<String> directory() async => folder.path;

  @override
  Future<String> sha256(String path) async => listEquals(File(path).readAsBytesSync(), content) ? good : 'b' * 64;

  @override
  Future<bool> canInstall() async => allowed;

  @override
  Future<void> openInstallSettings() async {
    settingsOpened++;
  }

  @override
  Future<void> install(String path) async {
    installed.add(File(path).readAsBytesSync());
  }
}

/// A stand-in for GitHub and the address it redirects to.
class Downloads {
  final requests = <http.BaseRequest>[];
  late Future<http.StreamedResponse> Function(http.BaseRequest request) answer;

  MockClient get client => MockClient.streaming((request, _) {
    requests.add(request);
    return answer(request);
  });
}

http.StreamedResponse reply(int status, List<int> bytes, [Map<String, String> headers = const {}]) =>
    http.StreamedResponse(Stream.value(bytes), status, contentLength: bytes.length, headers: headers);

class FixedPolicy implements UpdateSource {
  FixedPolicy(this.state);

  final UpdateState state;

  @override
  Future<UpdatePolicy?> fetch(int build) async => UpdatePolicy(state: state, latest: offer());
}

Future<void> reaches(ApkDownloader download, DownloadStage stage) async {
  if (download.stage != stage) {
    final reached = Completer<void>();
    void listen() {
      if (download.stage == stage && !reached.isCompleted) reached.complete();
    }
    download.addListener(listen);
    await reached.future.timeout(const Duration(seconds: 5));
    download.removeListener(listen);
  }
  await settle();
}

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  group('the transfer', () {
    test('kept bytes continue with a Range request, through the redirect, into the same file', () async {
      final folder = temporary();
      final part = File('${folder.path}/update-20-$good.part')..writeAsBytesSync(content.sublist(0, 4));
      final old = File('${folder.path}/update-15-$good.apk')..writeAsBytesSync([9]);
      final server = Downloads()
        ..answer = (request) async => request.url.host == 'github.com'
            ? reply(302, [], {'location': 'https://objects.example.test/signed?token=1'})
            : reply(206, content.sublist(4), {'content-range': 'bytes 4-9/10'});
      final phone = FakePhone(folder);
      final download = FileApkDownloader(platform: phone, client: server.client);

      download.show(offer(), 15);
      await settle();
      expect((download.stage, download.received), (DownloadStage.idle, 4), reason: 'found again after a restart');
      expect(old.existsSync(), isFalse, reason: 'the app has moved past that build');

      download.start();
      await reaches(download, DownloadStage.ready);
      expect(server.requests.map((r) => r.url.host), ['github.com', 'objects.example.test']);
      expect(server.requests.map((r) => r.headers['Range']), ['bytes=4-', 'bytes=4-']);
      expect(phone.installed, [content]);
      expect(part.existsSync(), isFalse);
    });

    test('a server that answers 200 to a Range starts over', () async {
      final folder = temporary();
      File('${folder.path}/update-20-$good.part').writeAsBytesSync([99, 99, 99, 99]);
      final server = Downloads()..answer = (_) async => reply(200, content);
      final phone = FakePhone(folder);
      final download = FileApkDownloader(platform: phone, client: server.client)..show(offer(), 15);
      await settle();
      download.start();
      await reaches(download, DownloadStage.ready);
      expect(server.requests.single.headers['Range'], 'bytes=4-');
      expect(phone.installed, [content]);
    });

    test('a lost connection keeps the bytes and continues from them by itself', () async {
      final folder = temporary();
      Stream<List<int>> broken() async* {
        yield content.sublist(0, 6);
        throw http.ClientException('lost');
      }
      final server = Downloads();
      server.answer = (_) async => server.requests.length == 1
          ? http.StreamedResponse(broken(), 200, contentLength: 10)
          : reply(206, content.sublist(6), {'content-range': 'bytes 6-9/10'});
      final phone = FakePhone(folder);
      final download = FileApkDownloader(platform: phone, client: server.client,
          retryDelays: const [Duration(milliseconds: 1)]);
      (DownloadProblem?, List<int>)? stopped;
      download.addListener(() {
        if (download.stage == DownloadStage.waiting) {
          stopped = (download.problem, File('${folder.path}/update-20-$good.part').readAsBytesSync());
        }
      });
      download.show(offer(), 15);
      await settle();
      download.start();
      await reaches(download, DownloadStage.ready);
      expect(stopped?.$1, DownloadProblem.connection);
      expect(stopped?.$2, content.sublist(0, 6));
      expect(server.requests.last.headers['Range'], 'bytes=6-');
      expect(phone.installed, [content]);
    });

    test('a file with the wrong hash is deleted, reported and never installed', () async {
      final folder = temporary();
      final server = Downloads()..answer = (_) async => reply(200, List.filled(10, 0));
      final phone = FakePhone(folder);
      final download = FileApkDownloader(platform: phone, client: server.client)..show(offer(), 15);
      await settle();
      download.start();
      await reaches(download, DownloadStage.failed);
      expect((download.problem, download.received), (DownloadProblem.mismatch, 0));
      expect(folder.listSync(), isEmpty);
      expect(phone.installed, isEmpty);
    });

    test('without the permission the settings open, and the file is installed later without a second download', () async {
      final server = Downloads()..answer = (_) async => reply(200, content);
      final phone = FakePhone(temporary())..allowed = false;
      final download = FileApkDownloader(platform: phone, client: server.client)..show(offer(), 15);
      await settle();
      download.start();
      await reaches(download, DownloadStage.ready);
      expect((phone.settingsOpened, download.needsPermission), (1, true));
      expect(phone.installed, isEmpty);

      phone.allowed = true;
      download.install();
      await settle();
      expect(phone.installed, [content]);
      expect(server.requests, hasLength(1));
    });
  });

  group('the screens', () {
    Future<void> pumpApp(WidgetTester tester, UpdateService service) async {
      await tester.pumpWidget(ClinicsApp(now: () => DateTime(2026, 11, 6), store: DemoClinicStore(DateTime(2026, 11, 6)),
          updates: service));
      await tester.pumpAndSettle();
    }

    /// Delivers what is queued, then draws what it changed.
    Future<void> deliver(WidgetTester tester) async {
      await tester.pump();
      await tester.pump();
    }

    testWidgets('a mandatory update stays over the app while it downloads, with the browser still reachable', (tester) async {
      final body = StreamController<List<int>>();
      final server = Downloads()..answer = (_) async => http.StreamedResponse(body.stream, 200, contentLength: 10);
      final download = FileApkDownloader(platform: FakePhone(temporary()), client: server.client);
      final opened = <Uri>[];
      await pumpApp(tester, UpdateService(source: FixedPolicy(UpdateState.mandatory), build: 15, downloader: download,
          open: (url) async { opened.add(url); return true; }));

      await tester.tap(find.widgetWithText(PillButton, 'تحديث الآن'));
      await deliver(tester);
      body.add(content.sublist(0, 5));
      await deliver(tester);
      expect(download.stage, DownloadStage.downloading);
      expect(find.text('تحديث مطلوب'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      expect(find.text('لاحقًا'), findsNothing);
      expect(find.text('إخفاء'), findsNothing);

      await tester.ensureVisible(find.text('تنزيل من المتصفح'));
      await tester.pump();
      await tester.tap(find.text('تنزيل من المتصفح'));
      expect(opened, [address]);

      download.cancel();
      await deliver(tester);
      expect(download.received, 5, reason: 'cancelling keeps what arrived');
      expect(find.text('تحديث مطلوب'), findsOneWidget);
    });

    testWidgets('an optional download can be hidden; the card returns to install, and can be postponed', (tester) async {
      final body = StreamController<List<int>>();
      final server = Downloads()..answer = (_) async => http.StreamedResponse(body.stream, 200, contentLength: 10);
      final phone = FakePhone(temporary());
      final download = FileApkDownloader(platform: phone, client: server.client);
      await pumpApp(tester, UpdateService(source: FixedPolicy(UpdateState.optional), build: 15, downloader: download));

      await tester.tap(find.widgetWithText(PillButton, 'تحديث'));
      await deliver(tester);
      body.add(content.sublist(0, 5));
      await deliver(tester);
      expect(find.text('50%'), findsOneWidget);
      await tester.tap(find.text('إخفاء'));
      await deliver(tester);
      expect(find.text('يتوفر إصدار جديد 0.2.0'), findsNothing);
      expect(find.text('المريض التالي'), findsOneWidget);
      expect(download.stage, DownloadStage.downloading);

      body.add(content.sublist(5));
      unawaited(body.close());
      // The end of a stream can need a turn of the real event loop, which pump() does not give.
      for (var turn = 0; turn < 100 && download.stage != DownloadStage.ready; turn++) {
        await tester.runAsync(settle);
        await tester.pump();
      }
      await tester.pump();
      expect(download.stage, DownloadStage.ready);
      expect(phone.installed, isEmpty, reason: 'nothing pops up over the work of a doctor who put the card away');
      expect(find.text('يتوفر إصدار جديد 0.2.0'), findsOneWidget);

      await tester.tap(find.widgetWithText(PillButton, 'تثبيت'));
      await deliver(tester);
      expect(phone.installed, [content]);
      await tester.tap(find.text('لاحقًا'));
      await deliver(tester);
      expect(find.text('يتوفر إصدار جديد 0.2.0'), findsNothing);
    });
  });
}
