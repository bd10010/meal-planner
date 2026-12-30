import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';

/// How the app looks (D-430), picked in More → Theme. All but [original]
/// share one style (its own fonts, white cards on a pale page, pill-shaped
/// chips) and differ in color. [original] is the look the app had before,
/// untouched: Android's font and the wallpaper's color.
///
/// The names are saved in the settings: never rename one.
enum AppLook {
  matcha('Matcha', 'Leaf green and butter yellow', _matcha),
  raspberry('Raspberry', 'Deep pink and pistachio', _raspberry),
  blueberry('Blueberry', 'Blue violet and pink', _blueberry),
  tangerine('Tangerine', 'Warm orange and mint', _tangerine),
  original('Original', 'As it was: your wallpaper\'s color', null);

  const AppLook(this.label, this.about, this._palette);

  final String label;
  final String about;
  final _Palette? _palette;

  /// Until the owner picks another.
  static const standard = matcha;

  /// The look saved as [name]; [standard] for none or an unknown one.
  static AppLook of(String? name) => values.asNameMap()[name] ?? standard;

  /// Three colors that show what it's like, for the list to pick from.
  /// [original]'s come from the [wallpaper]'s color.
  List<Color> swatch(Brightness brightness, {Color? wallpaper}) {
    final c = schemeFor(this, brightness, wallpaper: wallpaper);
    return [c.primary, c.primaryContainer, c.tertiaryContainer];
  }
}

/// The saved look. main.dart waits for it before the first frame, so the
/// app never opens in another one.
final savedLookProvider = StreamProvider<AppLook>(
  (ref) => ref.watch(settingsRepositoryProvider).watchLook().map(AppLook.of),
);

/// The look to show now.
final lookProvider = Provider<AppLook>(
  (ref) => ref.watch(savedLookProvider).value ?? AppLook.standard,
);

/// The wallpaper's color, light and dark, for a page that shows what the
/// original look is like; null where there's none.
class WallpaperColor extends InheritedWidget {
  const WallpaperColor({
    super.key,
    required this.light,
    required this.dark,
    required super.child,
  });

  final Color? light;
  final Color? dark;

  static Color? of(BuildContext context, Brightness brightness) {
    final w = context.dependOnInheritedWidgetOfExactType<WallpaperColor>();
    return brightness == Brightness.dark ? w?.dark : w?.light;
  }

  @override
  bool updateShouldNotify(WallpaperColor old) =>
      light != old.light || dark != old.dark;
}

/// The original look's color when there's no wallpaper color.
const _fallbackSeed = Color(0xFF3B7A57);

/// [look]'s colors. [wallpaper] is only used by [AppLook.original].
ColorScheme schemeFor(
  AppLook look,
  Brightness brightness, {
  Color? wallpaper,
}) =>
    look._palette?.scheme(brightness) ??
    ColorScheme.fromSeed(
      seedColor: wallpaper ?? _fallbackSeed,
      brightness: brightness,
    );

ThemeData themeFor(AppLook look, Brightness brightness, {Color? wallpaper}) {
  final scheme = schemeFor(look, brightness, wallpaper: wallpaper);
  return look == AppLook.original ? _originalTheme(scheme) : _newTheme(scheme);
}

/// The look before D-430. Leave it as it is: it's the way back.
ThemeData _originalTheme(ColorScheme scheme) => ThemeData(
  colorScheme: scheme,
  appBarTheme: const AppBarTheme(centerTitle: false),
  snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
);

const _bodyFont = 'Figtree';
const _titleFont = 'BricolageGrotesque';

/// The style the new looks share. Only colors, fonts and shapes: sizes and
/// spacing stay as they were, so every screen keeps its layout.
ThemeData _newTheme(ColorScheme c) {
  final base = ThemeData(
    colorScheme: c,
    fontFamily: _bodyFont,
    // For ≈, ⅓ and ⅔, which the body font doesn't have.
    fontFamilyFallback: const ['Roboto'],
  );
  final own = _textTheme(base.textTheme);
  // The same with Material's sizes, for the parts' own styles below: a
  // ThemeData's text styles have none until Theme.of adds them, so a title
  // set from `own` would be as small as the text around it (L-430).
  // `own` itself has to stay without: changing between looks blends their
  // text styles, which must all be of the same kind (L-431).
  final text = base.typography.englishLike.merge(own);
  const pill = StadiumBorder();
  final buttonText = WidgetStatePropertyAll(text.labelLarge);
  RoundedRectangleBorder round(double r) =>
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(r));
  OutlineInputBorder box(Color color, [double width = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: color, width: width),
  );

  return base.copyWith(
    textTheme: own,
    scaffoldBackgroundColor: c.surface,
    appBarTheme: AppBarTheme(
      centerTitle: false,
      backgroundColor: c.surface,
      scrolledUnderElevation: 0,
      titleTextStyle: text.titleLarge?.copyWith(color: c.onSurface),
    ),
    cardTheme: CardThemeData(
      color: c.brightness == Brightness.dark
          ? c.surfaceContainer
          : c.surfaceContainerLowest,
      elevation: 0,
      shape: round(20),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.surfaceContainerLowest,
      elevation: 0,
      indicatorColor: c.primaryContainer,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => text.labelMedium?.copyWith(
          color: states.contains(WidgetState.selected)
              ? c.onSurface
              : c.onSurfaceVariant,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected)
              ? c.onPrimaryContainer
              : c.onSurfaceVariant,
        ),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.label,
      labelStyle: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      unselectedLabelStyle: text.titleSmall?.copyWith(
        fontWeight: FontWeight.w500,
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: c.primary,
      foregroundColor: c.onPrimary,
      elevation: 3,
      shape: round(20),
      extendedTextStyle: text.labelLarge,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(textStyle: buttonText),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        textStyle: buttonText,
        side: WidgetStatePropertyAll(BorderSide(color: c.outlineVariant)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(textStyle: buttonText),
    ),
    // A soft track with the chosen part filled in, no lines.
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        side: const WidgetStatePropertyAll(BorderSide.none),
        shape: const WidgetStatePropertyAll(pill),
        textStyle: buttonText,
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? c.primary
              : c.surfaceContainerHighest,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? c.onSurface.withValues(alpha: 0.38)
              : states.contains(WidgetState.selected)
              ? c.onPrimary
              : c.onSurface,
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: pill,
      side: BorderSide.none,
      color: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? c.secondaryContainer
            : states.contains(WidgetState.disabled)
            ? c.onSurface.withValues(alpha: 0.06)
            : c.surfaceContainerHighest,
      ),
    ),
    checkboxTheme: CheckboxThemeData(shape: round(6)),
    dividerTheme: DividerThemeData(color: c.outlineVariant),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      titleTextStyle: text.titleLarge?.copyWith(color: c.onSurface),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      modalBackgroundColor: c.surface,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.brightness == Brightness.dark
          ? c.surfaceContainerHigh
          : c.surfaceContainerLowest,
      shape: round(16),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: round(16),
    ),
    // A text box's own `border` loses to these, so one that should look
    // otherwise (the round search boxes) sets all of them: [roundBox].
    inputDecorationTheme: InputDecorationThemeData(
      enabledBorder: box(c.outline),
      focusedBorder: box(c.primary, 2),
      disabledBorder: box(c.outlineVariant),
      errorBorder: box(c.error),
      focusedErrorBorder: box(c.error, 2),
    ),
  );
}

/// The body font's letters stand further apart in Material's sizes than
/// they were drawn for; closer also leaves long names more room.
TextTheme _textTheme(TextTheme t) {
  TextStyle? title(TextStyle? s, FontWeight weight) => s?.copyWith(
    fontFamily: _titleFont,
    fontWeight: weight,
    letterSpacing: -0.2,
  );
  return t.copyWith(
    displaySmall: title(t.displaySmall, FontWeight.w700),
    headlineMedium: title(t.headlineMedium, FontWeight.w700),
    headlineSmall: title(t.headlineSmall, FontWeight.w700),
    titleLarge: title(t.titleLarge, FontWeight.w700),
    titleMedium: title(t.titleMedium, FontWeight.w600),
    titleSmall: t.titleSmall?.copyWith(
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
    ),
    bodyLarge: t.bodyLarge?.copyWith(letterSpacing: 0.1),
    bodyMedium: t.bodyMedium?.copyWith(letterSpacing: 0.1),
    bodySmall: t.bodySmall?.copyWith(letterSpacing: 0.1),
    labelLarge: t.labelLarge?.copyWith(
      fontWeight: FontWeight.w600,
      letterSpacing: 0.1,
    ),
    labelMedium: t.labelMedium?.copyWith(letterSpacing: 0.1),
    labelSmall: t.labelSmall?.copyWith(letterSpacing: 0.1),
  );
}

/// A box with no line around it, such as a search box. The new looks give
/// every text box a line (above), which would win over `border` alone.
extension BorderlessBox on InputDecoration {
  InputDecoration get borderless => copyWith(
    enabledBorder: border,
    focusedBorder: border,
    disabledBorder: border,
  );
}

/// One look's colors: an accent, a second color to go with it, and
/// everything grey mixed from the accent, so the greys belong to it.
class _Palette {
  const _Palette({
    required this.accent,
    required this.soft,
    required this.onSoft,
    required this.picked,
    required this.second,
    required this.secondSoft,
    required this.onSecondSoft,
    required this.darkAccent,
    required this.onDarkAccent,
    required this.darkSoft,
    required this.onDarkSoft,
    required this.darkPicked,
    required this.darkSecond,
    required this.darkSecondSoft,
    required this.onDarkSecondSoft,
  });

  /// Buttons, links, what's chosen.
  final Color accent;

  /// The accent as a background: today's block, the chosen tab.
  final Color soft;
  final Color onSoft;

  /// A chosen chip.
  final Color picked;

  /// The second color, and as a background ("Start the day before").
  final Color second;
  final Color secondSoft;
  final Color onSecondSoft;

  final Color darkAccent;
  final Color onDarkAccent;
  final Color darkSoft;
  final Color onDarkSoft;
  final Color darkPicked;
  final Color darkSecond;
  final Color darkSecondSoft;
  final Color onDarkSecondSoft;

  ColorScheme scheme(Brightness brightness) {
    // Everything not named here (errors, the "fixed" colors) comes from
    // Material's own scheme for the accent.
    final rest = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
    );
    if (brightness == Brightness.light) {
      Color tint(double amount) => Color.lerp(Colors.white, accent, amount)!;
      Color ink(int grey, double amount) =>
          Color.lerp(Color.fromARGB(255, grey, grey, grey), accent, amount)!;
      return rest.copyWith(
        primary: accent,
        onPrimary: Colors.white,
        primaryContainer: soft,
        onPrimaryContainer: onSoft,
        secondary: accent,
        onSecondary: Colors.white,
        secondaryContainer: picked,
        onSecondaryContainer: onSoft,
        tertiary: second,
        onTertiary: Colors.white,
        tertiaryContainer: secondSoft,
        onTertiaryContainer: onSecondSoft,
        surface: tint(0.035),
        surfaceDim: tint(0.16),
        surfaceBright: Colors.white,
        surfaceContainerLowest: Colors.white,
        surfaceContainerLow: tint(0.055),
        surfaceContainer: tint(0.075),
        surfaceContainerHigh: tint(0.10),
        surfaceContainerHighest: tint(0.13),
        onSurface: ink(0x14, 0.10),
        onSurfaceVariant: ink(0x4A, 0.14),
        outline: ink(0x78, 0.14),
        outlineVariant: tint(0.24),
        surfaceTint: Colors.transparent,
      );
    }
    Color glow(int grey, double amount) =>
        Color.lerp(Color.fromARGB(255, grey, grey, grey), darkAccent, amount)!;
    return rest.copyWith(
      primary: darkAccent,
      onPrimary: onDarkAccent,
      primaryContainer: darkSoft,
      onPrimaryContainer: onDarkSoft,
      secondary: darkAccent,
      onSecondary: onDarkAccent,
      secondaryContainer: darkPicked,
      onSecondaryContainer: onDarkSoft,
      tertiary: darkSecond,
      tertiaryContainer: darkSecondSoft,
      onTertiaryContainer: onDarkSecondSoft,
      surface: glow(0x0F, 0.02),
      surfaceDim: glow(0x0F, 0.02),
      surfaceBright: glow(0x36, 0.05),
      surfaceContainerLowest: glow(0x14, 0.025),
      surfaceContainerLow: glow(0x17, 0.03),
      surfaceContainer: glow(0x1C, 0.035),
      surfaceContainerHigh: glow(0x25, 0.04),
      surfaceContainerHighest: glow(0x2E, 0.05),
      onSurface: glow(0xEA, 0.05),
      onSurfaceVariant: glow(0xBE, 0.08),
      outline: glow(0x88, 0.08),
      outlineVariant: glow(0x3E, 0.06),
      surfaceTint: Colors.transparent,
    );
  }
}

const _matcha = _Palette(
  accent: Color(0xFF3F6B1F),
  soft: Color(0xFFDDEDB8),
  onSoft: Color(0xFF1C2F08),
  picked: Color(0xFFCFE5A0),
  second: Color(0xFF7A5D00),
  secondSoft: Color(0xFFFFE9A3),
  onSecondSoft: Color(0xFF403000),
  darkAccent: Color(0xFFB9DB7E),
  onDarkAccent: Color(0xFF1B2E05),
  darkSoft: Color(0xFF32471B),
  onDarkSoft: Color(0xFFDDEDB8),
  darkPicked: Color(0xFF3F5A21),
  darkSecond: Color(0xFFF2CF63),
  darkSecondSoft: Color(0xFF544206),
  onDarkSecondSoft: Color(0xFFFFE9A3),
);

const _raspberry = _Palette(
  accent: Color(0xFFB01657),
  soft: Color(0xFFFFD9E5),
  onSoft: Color(0xFF44001F),
  picked: Color(0xFFFFC4D7),
  second: Color(0xFF56681A),
  secondSoft: Color(0xFFE3EFB8),
  onSecondSoft: Color(0xFF2A3506),
  darkAccent: Color(0xFFFFAFC9),
  onDarkAccent: Color(0xFF560029),
  darkSoft: Color(0xFF6B1A3D),
  onDarkSoft: Color(0xFFFFD9E5),
  darkPicked: Color(0xFF7E2249),
  darkSecond: Color(0xFFC6DA86),
  darkSecondSoft: Color(0xFF3F4C14),
  onDarkSecondSoft: Color(0xFFE3EFB8),
);

const _blueberry = _Palette(
  accent: Color(0xFF4A4FC4),
  soft: Color(0xFFE0E1FF),
  onSoft: Color(0xFF11135E),
  picked: Color(0xFFCDCFFF),
  second: Color(0xFF9A3568),
  secondSoft: Color(0xFFFFDBE9),
  onSecondSoft: Color(0xFF4A0A2B),
  darkAccent: Color(0xFFBDC0FF),
  onDarkAccent: Color(0xFF1B1D74),
  darkSoft: Color(0xFF34378A),
  onDarkSoft: Color(0xFFE0E1FF),
  darkPicked: Color(0xFF4246A3),
  darkSecond: Color(0xFFFFB0CF),
  darkSecondSoft: Color(0xFF6A2447),
  onDarkSecondSoft: Color(0xFFFFDBE9),
);

const _tangerine = _Palette(
  accent: Color(0xFFA94200),
  soft: Color(0xFFFFDFC7),
  onSoft: Color(0xFF3D1700),
  picked: Color(0xFFFFCDA8),
  second: Color(0xFF14695A),
  secondSoft: Color(0xFFCBF0E3),
  onSecondSoft: Color(0xFF05362C),
  darkAccent: Color(0xFFFFB787),
  onDarkAccent: Color(0xFF4A1D00),
  darkSoft: Color(0xFF6A3310),
  onDarkSoft: Color(0xFFFFDFC7),
  darkPicked: Color(0xFF7F3F15),
  darkSecond: Color(0xFF8FD8C3),
  darkSecondSoft: Color(0xFF14493D),
  onDarkSecondSoft: Color(0xFFCBF0E3),
);
