import 'package:flutter/material.dart';

import '../common/coming_soon.dart';

class PlanScreen extends StatelessWidget {
  const PlanScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Meal plan')),
      body: const ComingSoon(
        icon: Icons.calendar_month,
        message:
            'Your week of meals: generate a plan from your recipes, then tweak it.',
        phase: 'Coming in Phase 1c',
      ),
    );
  }
}
