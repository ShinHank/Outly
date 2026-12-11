import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static const _placeholder = 'REPLACE_ME';

  static bool get isConfigured => android.apiKey != _placeholder;

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: "AIzaSyCK08cFlnFpgPwTcQ_JHGpKq4BPfzom-kI",
    appId: "1:752983805555:android:33be1d1033a68c255ce406",
    messagingSenderId: "752983805555",
    projectId: "outly-b6542",
  );

  static FirebaseOptions get currentPlatform => android;
}
