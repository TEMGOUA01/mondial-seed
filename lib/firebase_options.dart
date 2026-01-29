import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    // Return a default configuration for demonstration
    // In a real app, you would use the FlutterFire CLI to generate this file
    if (kIsWeb) {
      return web;
    }

    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      case TargetPlatform.windows:
        return windows;
      case TargetPlatform.linux:
      case TargetPlatform.fuchsia:
        return windows;
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyB6soVxSyb2M7zU_tRsLUaMWFyx6GDsFrI',
    appId: '1:663520131938:android:f5c0bc0118c5da5a670a3b',
    messagingSenderId: '663520131938',
    projectId: 'mondial-seed-fa17d',
    storageBucket: 'mondial-seed-fa17d.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyB6soVxSyb2M7zU_tRsLUaMWFyx6GDsFrI',
    appId: '1:663520131938:ios:82c02a3ace455296670a3b',
    messagingSenderId: '663520131938',
    projectId: 'mondial-seed-fa17d',
    storageBucket: 'mondial-seed-fa17d.firebasestorage.app',
  );

  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyB6soVxSyb2M7zU_tRsLUaMWFyx6GDsFrI',
    appId: '1:663520131938:ios:82c02a3ace455296670a3b',
    messagingSenderId: '663520131938',
    projectId: 'mondial-seed-fa17d',
    storageBucket: 'mondial-seed-fa17d.firebasestorage.app',
  );

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyB6soVxSyb2M7zU_tRsLUaMWFyx6GDsFrI',
    appId: '1:663520131938:web:0944e2125d4a3f88670a3b',
    messagingSenderId: '663520131938',
    projectId: 'mondial-seed-fa17d',
    authDomain: 'mondial-seed-fa17d.firebaseapp.com',
    storageBucket: 'mondial-seed-fa17d.firebasestorage.app',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyB6soVxSyb2M7zU_tRsLUaMWFyx6GDsFrI',
    appId: '1:663520131938:web:9c4431f7a4f0ee1b670a3b',
    messagingSenderId: '663520131938',
    projectId: 'mondial-seed-fa17d',
    authDomain: 'mondial-seed-fa17d.firebaseapp.com',
    storageBucket: 'mondial-seed-fa17d.firebasestorage.app',
  );
}
