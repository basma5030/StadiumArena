import 'package:cloud_firestore/cloud_firestore.dart';

/// Run against the local Firestore Emulator (port 8085, see firebase.json):
///
///   flutter run --dart-define=USE_FIRESTORE_EMULATOR=true
///
/// Android emulator reaches the host machine at 10.0.2.2 (default). For a
/// real device pass the computer's LAN IP:
///   --dart-define=FIRESTORE_EMULATOR_HOST=192.168.1.10
///
/// These are compile-time constants, so the background service isolate sees
/// the same values as the UI.
const bool useFirestoreEmulator = bool.fromEnvironment(
  'USE_FIRESTORE_EMULATOR',
);
const String firestoreEmulatorHost = String.fromEnvironment(
  'FIRESTORE_EMULATOR_HOST',
  defaultValue: '10.0.2.2',
);
const int firestoreEmulatorPort = 8085;

void configureFirestore() {
  if (useFirestoreEmulator) {
    FirebaseFirestore.instance.useFirestoreEmulator(
      firestoreEmulatorHost,
      firestoreEmulatorPort,
    );
  }
}
