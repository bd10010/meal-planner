import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'app/app.dart';
import 'data/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final docs = await getApplicationDocumentsDirectory();
  runApp(
    ProviderScope(
      overrides: [documentsDirProvider.overrideWithValue(docs)],
      child: const MealPlannerApp(),
    ),
  );
}
