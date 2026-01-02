import 'package:firebase_core/firebase_core.dart';

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    // Return a default configuration for demonstration
    // In a real app, you would use the FlutterFire CLI to generate this file
    return const FirebaseOptions(
      apiKey: "AIzaSyB6soVxSyb2M7zU_tRsLUaMWFyx6GDsFrI",
      appId: "1:663520131938:android:f5c0bc0118c5da5a670a3b",
      messagingSenderId: "663520131938",
      projectId: "mondial-seed-fa17d",
    );
  }
}
