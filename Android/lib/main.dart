import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const project = String.fromEnvironment('FIREBASE_PROJECT_ID');
  const emulator = bool.fromEnvironment('USE_EMULATORS', defaultValue: true);
  const host = String.fromEnvironment(
    'EMULATOR_HOST',
    defaultValue: '10.0.2.2',
  );
  try {
    if (emulator) {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          projectId: 'demo-teammate',
          // Firebase Android validates the key format even in emulator mode.
          apiKey: 'AIza00000000000000000000000000000000000',
          appId: '1:1:android:1',
          messagingSenderId: '1',
          storageBucket: 'demo-teammate.appspot.com',
        ),
      );
      await FirebaseAuth.instance.useAuthEmulator(host, 9099);
      FirebaseFirestore.instance.useFirestoreEmulator(
        host,
        8080,
        automaticHostMapping: false,
      );
      FirebaseFunctions.instance.useFunctionsEmulator(host, 5001);
      await FirebaseStorage.instance.useStorageEmulator(host, 9199);
    } else {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          projectId: project,
          storageBucket: String.fromEnvironment('FIREBASE_STORAGE_BUCKET'),
          apiKey: String.fromEnvironment('FIREBASE_API_KEY'),
          appId: String.fromEnvironment('FIREBASE_APP_ID'),
          messagingSenderId: String.fromEnvironment('FIREBASE_SENDER_ID'),
        ),
      );
    }
    FirebaseFirestore.instance.settings = FirebaseFirestore.instance.settings
        .copyWith(persistenceEnabled: false);
    runApp(const TeamMateApp());
  } catch (_) {
    runApp(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Không thể khởi tạo Firebase. Vui lòng kiểm tra cấu hình ứng dụng.',
              ),
            ),
          ),
        ),
      ),
    );
  }
}
