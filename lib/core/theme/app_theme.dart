import 'package:flutter/material.dart';

import 'app_colors.dart';

/// The one corner radius, for every button, tile, field and card.
const cornerRadius = 12.0;

const _buttonText = TextStyle(fontSize: 16, fontWeight: FontWeight.w600);
final _buttonShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.circular(cornerRadius),
);
OutlineInputBorder _field(Color color, [double width = 1]) =>
    OutlineInputBorder(
      borderRadius: BorderRadius.circular(cornerRadius),
      borderSide: BorderSide(color: color, width: width),
    );

const brandGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [AppColors.primary, AppColors.primaryDark],
);

/// Paints the purple gradient behind enabled primary buttons.
Widget _gradientBackground(
  BuildContext context,
  Set<WidgetState> states,
  Widget? child,
) => states.contains(WidgetState.disabled)
    ? child!
    : Ink(
        // Buttons do not clip this, so it needs their corners too.
        decoration: BoxDecoration(
          gradient: brandGradient,
          borderRadius: BorderRadius.circular(cornerRadius),
        ),
        child: child,
      );

/// For actions that give something up, such as leaving the queue.
final dangerOutlinedStyle = OutlinedButton.styleFrom(
  foregroundColor: AppColors.danger,
  side: const BorderSide(color: AppColors.danger),
);

final teleQueueTheme = ThemeData(
  useMaterial3: true,
  // A touch dims what is touched, as on an iPhone. No ripples.
  splashFactory: NoSplash.splashFactory,
  highlightColor: AppColors.primary.withValues(alpha: 0.08),
  scaffoldBackgroundColor: AppColors.background,
  colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary).copyWith(
    primary: AppColors.primary,
    onPrimary: Colors.white,
    surface: AppColors.surface,
    onSurface: AppColors.textPrimary,
    onSurfaceVariant: AppColors.textSecondary,
    outlineVariant: AppColors.border,
    error: AppColors.danger,
  ),
  textTheme: const TextTheme(
    displayMedium: TextStyle(fontSize: 56, fontWeight: FontWeight.w700),
    headlineMedium: TextStyle(fontSize: 32, fontWeight: FontWeight.w700),
    headlineSmall: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
    titleLarge: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
    titleMedium: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
    bodyLarge: TextStyle(fontSize: 16),
    bodyMedium: TextStyle(fontSize: 15, height: 1.4),
    bodySmall: TextStyle(
      fontSize: 13,
      height: 1.4,
      color: AppColors.textSecondary,
    ),
    labelMedium: TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: AppColors.textSecondary,
    ),
  ),
  appBarTheme: const AppBarTheme(
    centerTitle: true,
    backgroundColor: AppColors.background,
    foregroundColor: AppColors.textPrimary,
    surfaceTintColor: Colors.transparent,
    titleTextStyle: TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w700,
      color: AppColors.textPrimary,
    ),
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: AppColors.surface,
    border: _field(AppColors.fieldBorder),
    enabledBorder: _field(AppColors.fieldBorder),
    focusedBorder: _field(AppColors.primary, 2),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      backgroundBuilder: _gradientBackground,
      minimumSize: const Size(64, 48),
      shape: _buttonShape,
      textStyle: _buttonText,
    ),
  ),
  outlinedButtonTheme: OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(64, 48),
      side: const BorderSide(color: AppColors.primary),
      shape: _buttonShape,
      textStyle: _buttonText,
    ),
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(
      minimumSize: const Size(64, 48),
      shape: _buttonShape,
      textStyle: _buttonText,
    ),
  ),
  iconButtonTheme: IconButtonThemeData(
    style: IconButton.styleFrom(shape: _buttonShape),
  ),
  navigationBarTheme: NavigationBarThemeData(
    // The chosen tab is purple, with no shape behind it.
    height: 60,
    indicatorColor: Colors.transparent,
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    labelTextStyle: WidgetStateProperty.resolveWith(
      (states) => TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: states.contains(WidgetState.selected)
            ? AppColors.primary
            : AppColors.textSecondary,
      ),
    ),
    backgroundColor: AppColors.surface,
    surfaceTintColor: Colors.transparent,
  ),
);
