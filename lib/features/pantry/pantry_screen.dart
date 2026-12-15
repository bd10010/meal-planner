import 'package:flutter/material.dart';

import '../common/coming_soon.dart';

class PantryScreen extends StatelessWidget {
  const PantryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pantry')),
      body: const ComingSoon(
        icon: Icons.kitchen,
        message: "What's in your kitchen and what's about to expire.",
        phase: 'Coming in Phase 2',
      ),
    );
  }
}
