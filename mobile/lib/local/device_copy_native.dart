import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;

import 'open_native.dart';
import 'phone_copy.dart';

/// The phone's copy, on Android only for now (D72).
PhoneCopy? devicePhoneCopy() {
  if (defaultTargetPlatform != TargetPlatform.android) return null;
  final connectivity = Connectivity();
  bool connected(List<ConnectivityResult> found) => found.any((each) => each != ConnectivityResult.none);
  return PhoneCopy(openFile: openLocalFile, deleteFile: deleteLocalFile,
      network: () async {
        try {
          return connected(await connectivity.checkConnectivity());
        } on Exception {
          // It cannot say, so the server is asked.
          return true;
        }
      },
      changed: connectivity.onConnectivityChanged.map(connected));
}
