import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_storage/firebase_storage.dart';

const bool useFirebaseEmulators = bool.fromEnvironment(
  'USE_FIREBASE_EMULATORS',
  defaultValue: false,
);

const String firebaseEmulatorHost = String.fromEnvironment(
  'FIREBASE_EMULATOR_HOST',
  defaultValue: '127.0.0.1',
);

Future<void> configureFirebaseEmulators() async {
  if (!useFirebaseEmulators) {
    debugPrint('🔥 Firebase Emulatoren: AUS');
    return;
  }

  if (!kDebugMode) {
    throw StateError('Firebase Emulatoren sind nur im Debug-Modus erlaubt.');
  }

  if (firebaseEmulatorHost.trim().isEmpty) {
    throw StateError('Firebase Emulator Host fehlt.');
  }

  debugPrint('🧪 Firebase Emulatoren: AN - Host $firebaseEmulatorHost');

  await FirebaseAuth.instance.useAuthEmulator(firebaseEmulatorHost, 9099);

  final firestore = FirebaseFirestore.instance;

  firestore.settings = const Settings(persistenceEnabled: false);

  firestore.useFirestoreEmulator(firebaseEmulatorHost, 8080);

  FirebaseFunctions.instance.useFunctionsEmulator(firebaseEmulatorHost, 5001);

  await FirebaseStorage.instance.useStorageEmulator(firebaseEmulatorHost, 9199);

  debugPrint('✅ Firebase Emulator-Konfiguration abgeschlossen');
}
