import 'package:flutter/material.dart';

import '../common/coming_soon.dart';

class ShoppingScreen extends StatelessWidget {
  const ShoppingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Shopping list')),
      body: const ComingSoon(
        icon: Icons.shopping_cart,
        message: "Everything to buy for this week's plan, grouped by aisle.",
        phase: 'Coming in Phase 1d',
      ),
    );
  }
}
