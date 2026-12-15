import 'package:flutter/material.dart';

import '../common/coming_soon.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: const ComingSoon(
        icon: Icons.more_horiz,
        message: 'Timers, backup and settings.',
        phase: 'Coming in Phase 1f and 1g',
      ),
    );
  }
}
