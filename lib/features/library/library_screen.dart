import 'package:flutter/material.dart';

import '../common/coming_soon.dart';

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Recipes')),
      body: const ComingSoon(
        icon: Icons.menu_book,
        message: 'All your recipes in a photo grid, with search and filters.',
        phase: 'Coming in Phase 1a',
      ),
    );
  }
}
