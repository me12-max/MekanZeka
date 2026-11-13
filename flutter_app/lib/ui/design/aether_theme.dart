import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'foundation/breakpoints.dart';
import 'foundation/colors.dart';
import 'foundation/density.dart';
import 'foundation/motion.dart';
import 'foundation/radius.dart';
import 'foundation/shadows.dart';
import 'foundation/spacing.dart';
import 'foundation/typography.dart';
import 'semantic/surfaces.dart';
import 'semantic/status.dart';

// ─── Barrel exports ──────────────────────────────────────────────────────────
export 'foundation/borders.dart';
export 'foundation/breakpoints.dart';
export 'foundation/colors.dart';
export 'foundation/density.dart';
export 'foundation/icons.dart';
export 'foundation/fonts.dart';
export 'foundation/accessibility.dart';
export 'foundation/motion.dart';
export 'foundation/radius.dart';
export 'foundation/shadows.dart';
export 'foundation/spacing.dart';
export 'foundation/typography.dart';
export 'semantic/adaptive.dart';
export 'semantic/agent.dart';
export 'semantic/editor.dart';
export 'semantic/git.dart';
export 'semantic/interaction.dart';
export 'semantic/status.dart';
export 'semantic/surfaces.dart';
export 'semantic/syntax.dart';

/// AetherOS Design System — Flutter ThemeData Adapter
///
/// Architecture:
/// ```
/// Foundation tokens  →  Semantic tokens  →  AetherTheme (this)  →  ThemeData
/// ```
///
/// [ThemeData] is the Flutter adapter, not the design system itself.
/// Workbench UI should prefer [AetherThemeTokens.of(context)] or semantic
/// tokens over ColorScheme roles when painting domain surfaces.
///
/// Default brightness is **light** (sprint decision). Dark theme is fully
/// preserved for backward compatibility.
ThemeData buildAetherTheme({
  Brightness brightness = Brightness.light,
  AetherDensityMode density = AetherDensityMode.standard,
  String? fontFamily,
}) {
  final isLight = brightness == Brightness.light;
  final tokens = isLight ? AetherThemeTokens.light() : AetherThemeTokens.dark();
  final visualDensity = AetherDensity.toVisualDensity(density);
  final textTheme = AetherTypography.textTheme;

  // Status colors for the active brightness (only those used below)
  final statusDanger =
      isLight ? AetherLightStatus.danger : AetherStatus.danger;
  final statusDangerContainer =
      isLight ? AetherLightStatus.dangerContainer : AetherStatus.dangerContainer;
  const onStatus = AetherColorPrimitives.neutral1000;

  final colorScheme = ColorScheme(
    brightness: brightness,
    primary: tokens.accent,
    onPrimary: tokens.onAccent,
    primaryContainer: tokens.accentMuted,
    onPrimaryContainer: tokens.textPrimary,
    secondary: isLight
        ? AetherColorPrimitives.teal200
        : AetherColorPrimitives.teal400,
    onSecondary: tokens.onAccent,
    secondaryContainer: isLight
        ? AetherColorPrimitives.lightSuccessContainer
        : AetherColorPrimitives.teal100,
    onSecondaryContainer: tokens.textPrimary,
    tertiary: isLight ? AetherColorPrimitives.lightInfo : AetherColorPrimitives.blue400,
    onTertiary: tokens.onAccent,
    tertiaryContainer: isLight
        ? AetherColorPrimitives.lightInfoContainer
        : AetherColorPrimitives.blue100,
    onTertiaryContainer: tokens.textPrimary,
    error: statusDanger,
    onError: onStatus,
    errorContainer: statusDangerContainer,
    onErrorContainer: tokens.textPrimary,
    surface: tokens.panel,
    onSurface: tokens.textPrimary,
    surfaceContainerHighest: tokens.elevated,
    onSurfaceVariant: tokens.textSecondary,
    outline: tokens.border,
    outlineVariant: isLight
        ? AetherColorPrimitives.withAlpha(AetherColorPrimitives.lightBorder, 0.7)
        : AetherColorPrimitives.withAlpha(AetherColorPrimitives.neutral1000, 0.08),
    shadow: const Color(0xFF000000),
    scrim: tokens.overlay,
    inverseSurface: isLight ? tokens.textPrimary : tokens.textPrimary,
    onInverseSurface: isLight ? tokens.panel : tokens.textPrimary,
    inversePrimary: tokens.accentHover,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: colorScheme,
    extensions: <ThemeExtension<dynamic>>[tokens],
    textTheme: textTheme.apply(
      bodyColor: tokens.textPrimary,
      displayColor: tokens.textPrimary,
      fontFamily: fontFamily,
    ),
    scaffoldBackgroundColor: tokens.canvas,
    canvasColor: tokens.canvas,
    visualDensity: visualDensity,
    materialTapTargetSize: density == AetherDensityMode.comfortable
        ? MaterialTapTargetSize.padded
        : MaterialTapTargetSize.shrinkWrap,

    // ─── AppBar / title bar ────────────────────────────────────────────────
    appBarTheme: AppBarTheme(
      backgroundColor: tokens.chrome,
      foregroundColor: tokens.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: AetherTypography.uiSubtitle.copyWith(
        color: tokens.textPrimary,
      ),
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness:
            isLight ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: tokens.canvas,
        systemNavigationBarIconBrightness:
            isLight ? Brightness.dark : Brightness.light,
      ),
    ),

    // ─── Cards ─────────────────────────────────────────────────────────────
    cardTheme: CardThemeData(
      color: tokens.elevated,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: AetherRadius.cardR),
      clipBehavior: Clip.antiAlias,
    ),

    // ─── Inputs ────────────────────────────────────────────────────────────
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: tokens.input,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AetherSpacing.md,
        vertical: AetherSpacing.sm,
      ),
      border: OutlineInputBorder(
        borderRadius: AetherRadius.inputR,
        borderSide: BorderSide(color: tokens.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: AetherRadius.inputR,
        borderSide: BorderSide(color: tokens.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AetherRadius.inputR,
        borderSide: BorderSide(color: tokens.accent, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: AetherRadius.inputR,
        borderSide: BorderSide(color: statusDanger, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: AetherRadius.inputR,
        borderSide: BorderSide(color: statusDanger, width: 1.5),
      ),
      hintStyle: AetherTypography.uiCaption.copyWith(
        color: tokens.textTertiary,
      ),
      labelStyle: AetherTypography.uiCaption.copyWith(
        color: tokens.textSecondary,
      ),
      errorStyle: AetherTypography.uiCaption.copyWith(
        color: statusDanger,
      ),
      prefixIconColor: tokens.textSecondary,
      suffixIconColor: tokens.textSecondary,
      isDense: density != AetherDensityMode.comfortable,
    ),

    // ─── Buttons ───────────────────────────────────────────────────────────
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: Size(0, AetherDensity.inputHeight(density)),
        padding: const EdgeInsets.symmetric(
          horizontal: AetherSpacing.lg,
          vertical: AetherSpacing.sm,
        ),
        shape: RoundedRectangleBorder(borderRadius: AetherRadius.buttonR),
        textStyle: AetherTypography.uiLabel,
        elevation: 0,
        backgroundColor: tokens.accent,
        foregroundColor: tokens.onAccent,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        minimumSize: Size(0, AetherDensity.inputHeight(density)),
        padding: const EdgeInsets.symmetric(
          horizontal: AetherSpacing.lg,
          vertical: AetherSpacing.sm,
        ),
        shape: RoundedRectangleBorder(borderRadius: AetherRadius.buttonR),
        textStyle: AetherTypography.uiLabel,
        elevation: 0,
        backgroundColor: tokens.elevated,
        foregroundColor: tokens.textPrimary,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: Size(0, AetherDensity.inputHeight(density)),
        padding: const EdgeInsets.symmetric(
          horizontal: AetherSpacing.lg,
          vertical: AetherSpacing.sm,
        ),
        shape: RoundedRectangleBorder(borderRadius: AetherRadius.buttonR),
        side: BorderSide(color: tokens.border),
        textStyle: AetherTypography.uiLabel,
        foregroundColor: tokens.textPrimary,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: Size(0, AetherDensity.toolbarHeight(density)),
        padding: const EdgeInsets.symmetric(
          horizontal: AetherSpacing.md,
          vertical: AetherSpacing.xs,
        ),
        shape: RoundedRectangleBorder(borderRadius: AetherRadius.buttonR),
        textStyle: AetherTypography.uiLabel,
        foregroundColor: tokens.accent,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: Size(
          AetherDensity.toolbarHeight(density),
          AetherDensity.toolbarHeight(density),
        ),
        foregroundColor: tokens.textSecondary,
        hoverColor: AetherColorPrimitives.withAlpha(tokens.textPrimary, 0.06),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: tokens.accent,
      foregroundColor: tokens.onAccent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: AetherRadius.mdR),
    ),

    // ─── Chips ─────────────────────────────────────────────────────────────
    chipTheme: ChipThemeData(
      backgroundColor: tokens.elevated,
      selectedColor: tokens.accentMuted,
      disabledColor: tokens.panel,
      labelStyle: AetherTypography.uiLabel.copyWith(
        color: tokens.textPrimary,
      ),
      secondaryLabelStyle: AetherTypography.uiLabel.copyWith(
        color: tokens.textSecondary,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AetherSpacing.sm,
        vertical: AetherSpacing.xxs,
      ),
      shape: RoundedRectangleBorder(borderRadius: AetherRadius.chipR),
      side: BorderSide.none,
    ),

    // ─── Dialogs & sheets ──────────────────────────────────────────────────
    dialogTheme: DialogThemeData(
      backgroundColor: tokens.dialog,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: AetherRadius.dialogR),
      titleTextStyle: AetherTypography.uiTitle.copyWith(
        color: tokens.textPrimary,
      ),
      contentTextStyle: AetherTypography.uiBody.copyWith(
        color: tokens.textSecondary,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: tokens.dialog,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AetherRadius.md),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      showDragHandle: true,
      dragHandleColor: tokens.textTertiary,
    ),

    // ─── Navigation ────────────────────────────────────────────────────────
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: tokens.chrome,
      indicatorColor: tokens.accentMuted,
      elevation: 0,
      height: 56,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return AetherTypography.uiMicro.copyWith(
          color: selected ? tokens.accent : tokens.textSecondary,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 22,
          color: selected ? tokens.accent : tokens.textSecondary,
        );
      }),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: tokens.chrome,
      indicatorColor: tokens.accentMuted,
      selectedIconTheme: IconThemeData(
        color: tokens.accent,
        size: 22,
      ),
      unselectedIconTheme: IconThemeData(
        color: tokens.textSecondary,
        size: 22,
      ),
      selectedLabelTextStyle: AetherTypography.uiMicro.copyWith(
        color: tokens.accent,
      ),
      unselectedLabelTextStyle: AetherTypography.uiMicro.copyWith(
        color: tokens.textSecondary,
      ),
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: tokens.sidebar,
      elevation: 0,
      shape: const RoundedRectangleBorder(),
    ),
    tabBarTheme: TabBarThemeData(
      indicatorColor: tokens.accent,
      labelColor: tokens.textPrimary,
      unselectedLabelColor: tokens.textSecondary,
      labelStyle: AetherTypography.uiLabel,
      unselectedLabelStyle: AetherTypography.uiLabel,
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: tokens.border,
    ),

    // ─── Lists & dividers ──────────────────────────────────────────────────
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AetherSpacing.md,
        vertical: AetherSpacing.xxs,
      ),
      dense: density != AetherDensityMode.comfortable,
      iconColor: tokens.textSecondary,
      textColor: tokens.textPrimary,
      titleTextStyle: AetherTypography.uiBody.copyWith(
        color: tokens.textPrimary,
      ),
      subtitleTextStyle: AetherTypography.uiCaption.copyWith(
        color: tokens.textSecondary,
      ),
      shape: RoundedRectangleBorder(borderRadius: AetherRadius.xsR),
    ),
    dividerTheme: DividerThemeData(
      color: tokens.border,
      thickness: 1,
      space: 1,
    ),

    // ─── Feedback ──────────────────────────────────────────────────────────
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: tokens.popup,
      contentTextStyle: AetherTypography.uiBody.copyWith(
        color: tokens.textPrimary,
      ),
      shape: RoundedRectangleBorder(borderRadius: AetherRadius.smR),
      elevation: 0,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: tokens.tooltip,
        borderRadius: AetherRadius.xsR,
        boxShadow: AetherShadows.tooltip,
      ),
      textStyle: AetherTypography.uiCaption.copyWith(
        color: isLight ? tokens.panel : tokens.textPrimary,
      ),
      waitDuration: AetherMotion.tooltip,
    ),

    // ─── Progress & selection ──────────────────────────────────────────────
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: tokens.accent,
      linearTrackColor: tokens.elevated,
      circularTrackColor: tokens.elevated,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return tokens.onAccent;
        }
        return tokens.textSecondary;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return tokens.accent;
        }
        return tokens.elevated;
      }),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return tokens.accent;
        }
        return Colors.transparent;
      }),
      checkColor: WidgetStatePropertyAll(tokens.onAccent),
      side: BorderSide(color: tokens.border),
      shape: RoundedRectangleBorder(borderRadius: AetherRadius.xxsR),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return tokens.accent;
        }
        return tokens.textSecondary;
      }),
    ),

    // ─── Popup / menu ──────────────────────────────────────────────────────
    popupMenuTheme: PopupMenuThemeData(
      color: tokens.popup,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: AetherRadius.menuR),
      textStyle: AetherTypography.uiBody.copyWith(color: tokens.textPrimary),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(tokens.popup),
        elevation: const WidgetStatePropertyAll(0),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: AetherRadius.menuR),
        ),
      ),
    ),

    // ─── Scrollbar ─────────────────────────────────────────────────────────
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(
        AetherColorPrimitives.withAlpha(tokens.textPrimary, isLight ? 0.30 : 0.25),
      ),
      radius: const Radius.circular(AetherRadius.full),
      thickness: const WidgetStatePropertyAll(6),
    ),
    dividerColor: tokens.border,
    disabledColor: tokens.textDisabled,
    highlightColor: AetherColorPrimitives.withAlpha(tokens.textPrimary, 0.06),
    splashColor: AetherColorPrimitives.withAlpha(tokens.textPrimary, 0.10),
    hoverColor: AetherColorPrimitives.withAlpha(tokens.textPrimary, 0.06),
    focusColor: AetherColorPrimitives.withAlpha(tokens.accent, 0.10),
  );
}

/// Quick token access from [BuildContext].
extension AetherThemeX on BuildContext {
  ThemeData get aetherTheme => Theme.of(this);
  ColorScheme get aetherColorScheme => Theme.of(this).colorScheme;
  TextTheme get aetherText => Theme.of(this).textTheme;
  AetherThemeTokens get aetherTokens => AetherThemeTokens.of(this);

  AetherWindowClass get windowClass => AetherBreakpoints.windowClassOf(this);
  AetherLayoutMode get layoutMode => AetherBreakpoints.layoutModeOf(this);
}
