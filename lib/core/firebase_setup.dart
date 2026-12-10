import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../firebase_options.dart';

/// Run with `--dart-define=USE_EMULATOR=true` to use the local Firebase
/// emulators (a throw-away demo project) instead of the real project.
const bool useEmulator = bool.fromEnvironment('USE_EMULATOR');

FirebaseOptions firebaseOptions() => useEmulator
    ? const FirebaseOptions(
        apiKey: 'demo-key',
        appId: '1:1:web:1',
        messagingSenderId: '1',
        projectId: 'demo-higher-edu',
      )
    : DefaultFirebaseOptions.currentPlatform;

Future<void> connectEmulators(FirebaseApp app) async {
  if (!useEmulator) return;
  await FirebaseAuth.instanceFor(app: app).useAuthEmulator('localhost', 9099);
  FirebaseFirestore.instanceFor(app: app).useFirestoreEmulator('localhost', 8080);
}
