import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../core/widgets/reconnect.dart';
import '../services/account_service.dart';
import '../services/priority_service.dart';
import '../services/queue_service.dart';
import '../services/sample_mc_service.dart';
import '../services/video_service.dart';
import 'auth_gate.dart';

class TeleQueueApp extends StatelessWidget {
  const TeleQueueApp({
    super.key,
    required this.accounts,
    required this.queue,
    required this.priority,
    required this.video,
    required this.sampleMc,
  });
  final AccountService accounts;
  final QueueService queue;
  final PriorityService priority;
  final VideoService video;
  final SampleMcService sampleMc;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'TeleQueue (Simulation)',
    debugShowCheckedModeBanner: false,
    theme: teleQueueTheme,
    builder: (context, child) =>
        Reconnect(reconnect: queue.reconnect, child: child!),
    home: AuthGate(
      accounts: accounts,
      queue: queue,
      priority: priority,
      video: video,
      sampleMc: sampleMc,
    ),
  );
}
