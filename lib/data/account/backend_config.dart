/// The online part (Phase 5, D-271, D-272). These are public by design:
/// row-level security on the server decides what each account can reach.
/// The secret keys and the database password are never in the repo; they
/// live in `B:/Personal/MealPlanner_Keys/`.
abstract final class BackendConfig {
  /// The Supabase project `meal-planner` (US East).
  static const supabaseUrl = 'https://yrifijifsjenxmaswqyt.supabase.co';

  /// Its publishable key.
  static const supabasePublishableKey =
      'sb_publishable_H9T32IRyaHig2NeFyEWvMA_LzXOS9A0';

  /// Google Cloud project "Meal Planner": the Web client, which Supabase
  /// checks ID tokens against. The Android client (package and release
  /// key's SHA-1) needs no id in the app.
  static const googleWebClientId =
      '765432745694-6s7jgji2859e4va2re3hop5npr4ppdov.apps.googleusercontent.com';

  /// The iPhone client in the same project (D-470). Null until it's made:
  /// then an iPhone says that signing in isn't ready yet. Its reversed form
  /// must also be a URL scheme in `ios/Runner/Info.plist`.
  static const String? googleIosClientId = null;
}
