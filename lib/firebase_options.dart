// File generated from google-services.json for project: expertise-app1
// DO NOT EDIT — regenerate with: flutterfire configure

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'DefaultFirebaseOptions have not been configured for web - '
        'you can register a web app in the Firebase Console.',
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for ios - '
          'you can register an iOS app in the Firebase Console.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBRIwXpnvI8pvmDh4zNYv4iHGDReNo7IcA',
    appId: '1:1070726068431:android:6eef9eba36a18d87c15fba',
    messagingSenderId: '1070726068431',
    projectId: 'expertise-app1',
    storageBucket: 'expertise-app1.firebasestorage.app',
  );
}
