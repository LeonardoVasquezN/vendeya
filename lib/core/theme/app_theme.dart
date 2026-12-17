import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_constants.dart';

/// Tema visual centralizado: plano, claro y sin sombras pesadas.
class AppTheme {
  AppTheme._();

  static const _cifras = [FontFeature.tabularFigures()];

  static ThemeData get claro {
    final esquema = ColorScheme.fromSeed(
      seedColor: AppColors.primario,
      brightness: Brightness.light,
    ).copyWith(
      primary: AppColors.primario,
      onPrimary: Colors.white,
      surface: AppColors.fondo,
      onSurface: AppColors.textoPrincipal,
      onSurfaceVariant: AppColors.textoSecundario,
      outline: AppColors.borde,
      outlineVariant: AppColors.borde,
      error: AppColors.error,
    );

    OutlineInputBorder borde(Color color, [double ancho = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadios.control),
          borderSide: BorderSide(color: color, width: ancho),
        );

    final forma = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadios.control),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: esquema,
      scaffoldBackgroundColor: AppColors.superficie,
      splashFactory: InkRipple.splashFactory,
      textTheme: _textTheme(),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.fondo,
        foregroundColor: AppColors.textoPrincipal,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: Border(bottom: BorderSide(color: AppColors.borde)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.fondo,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        hintStyle: const TextStyle(color: AppColors.textoSecundario),
        labelStyle: const TextStyle(color: AppColors.textoSecundario),
        border: borde(AppColors.borde),
        enabledBorder: borde(AppColors.borde),
        focusedBorder: borde(AppColors.primario, 1.5),
        errorBorder: borde(AppColors.error),
        focusedErrorBorder: borde(AppColors.error, 1.5),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primario,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(52),
          elevation: 0,
          shape: forma,
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textoPrincipal,
          minimumSize: const Size.fromHeight(52),
          side: const BorderSide(color: AppColors.borde),
          shape: forma,
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primario,
          shape: forma,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.fondo,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadios.tarjeta),
          side: const BorderSide(color: AppColors.borde),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.borde,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: AppColors.textoPrincipal,
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: forma,
      ),
    );
  }

  static TextTheme _textTheme() {
    const base = TextStyle(
      color: AppColors.textoPrincipal,
      fontFeatures: _cifras, // números alineados en precios y totales
    );
    return TextTheme(
      headlineMedium:
          base.copyWith(fontSize: 26, fontWeight: FontWeight.w700),
      titleLarge: base.copyWith(fontSize: 20, fontWeight: FontWeight.w600),
      titleMedium: base.copyWith(fontSize: 16, fontWeight: FontWeight.w600),
      bodyLarge: base.copyWith(fontSize: 16),
      bodyMedium: base.copyWith(fontSize: 14),
      bodySmall: base.copyWith(fontSize: 12, color: AppColors.textoSecundario),
      labelLarge: base.copyWith(fontSize: 14, fontWeight: FontWeight.w600),
    );
  }
}
