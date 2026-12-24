import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'app/telequeue_app.dart';
import 'emulators.dart';
import 'firebase_options.dart';
import 'services/account_service.dart';
import 'services/priority_service.dart';
import 'services/queue_service.dart';
import 'services/sample_mc_service.dart';
import 'services/video_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (useEmulators) await connectToEmulators();
  runApp(
    TeleQueueApp(
      accounts: FirebaseAccountService(),
      queue: FirebaseQueueService(),
      priority: FirebasePriorityService(),
      video: LiveKitVideoService(),
      sampleMc: FirebaseSampleMcService(),
    ),
  );
}
