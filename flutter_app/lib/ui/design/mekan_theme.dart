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

/// MekanZeka Design System — Flutter ThemeData Adapter
///
/// Architecture:
/// ```
/// Foundation tokens  →  Semantic tokens  →  MekanTheme (this)  →  ThemeData
/// ```
///
/// [ThemeData] is the Flutter adapter, not the design system itself.
/// Workbench UI should prefer [MekanThemeTokens.of(context)] or semantic
/// tokens over ColorScheme roles when painting domain surfaces.
///
/// Default brightness is **light** (sprint decision). Dark theme is fully
/// preserved for backward compatibility.
ThemeData buildMekanTheme({
  Brightness brightness = Brightness.light,
  MekanDensityMode density = MekanDensityMode.standard,
  String? fontFamily,
}) {
  final isLight = brightness == Brightness.light;
  final tokens = isLight ? MekanThemeTokens.light() : MekanThemeTokens.dark();
  final visualDensity = MekanDensity.toVisualDensity(density);
  final textTheme = MekanTypography.textTheme;

  // Status colors for the active brightness (only those used below)
  final statusDanger =
      isLight ? MekanLightStatus.danger : MekanStatus.danger;
  final statusDangerContainer =
      isLight ? MekanLightStatus.dangerContainer : MekanStatus.dangerContainer;
  const onStatus = MekanColorPrimitives.neutral1000;

  final colorScheme = ColorScheme(
    brightness: brightness,
    primary: tokens.accent,
    onPrimary: tokens.onAccent,
    primaryContainer: tokens.accentMuted,
    onPrimaryContainer: tokens.textPrimary,
    secondary: isLight
        ? MekanColorPrimitives.teal200
        : MekanColorPrimitives.teal400,
    onSecondary: tokens.onAccent,
    secondaryContainer: isLight
        ? MekanColorPrimitives.lightSuccessContainer
        : MekanColorPrimitives.teal100,
    onSecondaryContainer: tokens.textPrimary,
    tertiary: isLight ? MekanColorPrimitives.lightInfo : MekanColorPrimitives.blue400,
    onTertiary: tokens.onAccent,
    tertiaryContainer: isLight
        ? MekanColorPrimitives.lightInfoContainer
        : MekanColorPrimitives.blue100,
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
        ? MekanColorPrimitives.withAlpha(MekanColorPrimitives.lightBorder, 0.7)
        : MekanColorPrimitives.withAlpha(MekanColorPrimitives.neutral1000, 0.08),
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
    materialTapTargetSize: density == MekanDensityMode.comfortable
        ? MaterialTapTargetSize.padded
        : MaterialTapTargetSize.shrinkWrap,

    // ─── AppBar / title bar ────────────────────────────────────────────────
    appBarTheme: AppBarTheme(
      backgroundColor: tokens.chrome,
      foregroundColor: tokens.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: MekanTypography.uiSubtitle.copyWith(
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
      shape: RoundedRectangleBorder(borderRadius: MekanRadius.cardR),
      clipBehavior: Clip.antiAlias,
    ),

    // ─── Inputs ────────────────────────────────────────────────────────────
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: tokens.input,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: MekanSpacing.md,
        vertical: MekanSpacing.sm,
      ),
      border: OutlineInputBorder(
        borderRadius: MekanRadius.inputR,
        borderSide: BorderSide(color: tokens.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: MekanRadius.inputR,
        borderSide: BorderSide(color: tokens.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: MekanRadius.inputR,
        borderSide: BorderSide(color: tokens.accent, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: MekanRadius.inputR,
        borderSide: BorderSide(color: statusDanger, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: MekanRadius.inputR,
        borderSide: BorderSide(color: statusDanger, width: 1.5),
      ),
      hintStyle: MekanTypography.uiCaption.copyWith(
        color: tokens.textTertiary,
      ),
      labelStyle: MekanTypography.uiCaption.copyWith(
        color: tokens.textSecondary,
      ),
      errorStyle: MekanTypography.uiCaption.copyWith(
        color: statusDanger,
      ),
      prefixIconColor: tokens.textSecondary,
      suffixIconColor: tokens.textSecondary,
      isDense: density != MekanDensityMode.comfortable,
    ),

    // ─── Buttons ───────────────────────────────────────────────────────────
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: Size(0, MekanDensity.inputHeight(density)),
        padding: const EdgeInsets.symmetric(
          horizontal: MekanSpacing.lg,
          vertical: MekanSpacing.sm,
        ),
        shape: RoundedRectangleBorder(borderRadius: MekanRadius.buttonR),
        textStyle: MekanTypography.uiLabel,
        elevation: 0,
        backgroundColor: tokens.accent,
        foregroundColor: tokens.onAccent,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        minimumSize: Size(0, MekanDensity.inputHeight(density)),
        padding: const EdgeInsets.symmetric(
          horizontal: MekanSpacing.lg,
          vertical: MekanSpacing.sm,
        ),
        shape: RoundedRectangleBorder(borderRadius: MekanRadius.buttonR),
        textStyle: MekanTypography.uiLabel,
        elevation: 0,
        backgroundColor: tokens.elevated,
        foregroundColor: tokens.textPrimary,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: Size(0, MekanDensity.inputHeight(density)),
        padding: const EdgeInsets.symmetric(
          horizontal: MekanSpacing.lg,
          vertical: MekanSpacing.sm,
        ),
        shape: RoundedRectangleBorder(borderRadius: MekanRadius.buttonR),
        side: BorderSide(color: tokens.border),
        textStyle: MekanTypography.uiLabel,
        foregroundColor: tokens.textPrimary,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: Size(0, MekanDensity.toolbarHeight(density)),
        padding: const EdgeInsets.symmetric(
          horizontal: MekanSpacing.md,
          vertical: MekanSpacing.xs,
        ),
        shape: RoundedRectangleBorder(borderRadius: MekanRadius.buttonR),
        textStyle: MekanTypography.uiLabel,
        foregroundColor: tokens.accent,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: Size(
          MekanDensity.toolbarHeight(density),
          MekanDensity.toolbarHeight(density),
        ),
        foregroundColor: tokens.textSecondary,
        hoverColor: MekanColorPrimitives.withAlpha(tokens.textPrimary, 0.06),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: tokens.accent,
      foregroundColor: tokens.onAccent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: MekanRadius.mdR),
    ),

    // ─── Chips ─────────────────────────────────────────────────────────────
    chipTheme: ChipThemeData(
      backgroundColor: tokens.elevated,
      selectedColor: tokens.accentMuted,
      disabledColor: tokens.panel,
      labelStyle: MekanTypography.uiLabel.copyWith(
        color: tokens.textPrimary,
      ),
      secondaryLabelStyle: MekanTypography.uiLabel.copyWith(
        color: tokens.textSecondary,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: MekanSpacing.sm,
        vertical: MekanSpacing.xxs,
      ),
      shape: RoundedRectangleBorder(borderRadius: MekanRadius.chipR),
      side: BorderSide.none,
    ),

    // ─── Dialogs & sheets ──────────────────────────────────────────────────
    dialogTheme: DialogThemeData(
      backgroundColor: tokens.dialog,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: MekanRadius.dialogR),
      titleTextStyle: MekanTypography.uiTitle.copyWith(
        color: tokens.textPrimary,
      ),
      contentTextStyle: MekanTypography.uiBody.copyWith(
        color: tokens.textSecondary,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: tokens.dialog,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(MekanRadius.md),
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
        return MekanTypography.uiMicro.copyWith(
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
      selectedLabelTextStyle: MekanTypography.uiMicro.copyWith(
        color: tokens.accent,
      ),
      unselectedLabelTextStyle: MekanTypography.uiMicro.copyWith(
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
      labelStyle: MekanTypography.uiLabel,
      unselectedLabelStyle: MekanTypography.uiLabel,
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: tokens.border,
    ),

    // ─── Lists & dividers ──────────────────────────────────────────────────
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: MekanSpacing.md,
        vertical: MekanSpacing.xxs,
      ),
      dense: density != MekanDensityMode.comfortable,
      iconColor: tokens.textSecondary,
      textColor: tokens.textPrimary,
      titleTextStyle: MekanTypography.uiBody.copyWith(
        color: tokens.textPrimary,
      ),
      subtitleTextStyle: MekanTypography.uiCaption.copyWith(
        color: tokens.textSecondary,
      ),
      shape: RoundedRectangleBorder(borderRadius: MekanRadius.xsR),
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
      contentTextStyle: MekanTypography.uiBody.copyWith(
        color: tokens.textPrimary,
      ),
      shape: RoundedRectangleBorder(borderRadius: MekanRadius.smR),
      elevation: 0,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: tokens.tooltip,
        borderRadius: MekanRadius.xsR,
        boxShadow: MekanShadows.tooltip,
      ),
      textStyle: MekanTypography.uiCaption.copyWith(
        color: isLight ? tokens.panel : tokens.textPrimary,
      ),
      waitDuration: MekanMotion.tooltip,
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
      shape: RoundedRectangleBorder(borderRadius: MekanRadius.xxsR),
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
      shape: RoundedRectangleBorder(borderRadius: MekanRadius.menuR),
      textStyle: MekanTypography.uiBody.copyWith(color: tokens.textPrimary),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(tokens.popup),
        elevation: const WidgetStatePropertyAll(0),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: MekanRadius.menuR),
        ),
      ),
    ),

    // ─── Scrollbar ─────────────────────────────────────────────────────────
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(
        MekanColorPrimitives.withAlpha(tokens.textPrimary, isLight ? 0.30 : 0.25),
      ),
      radius: const Radius.circular(MekanRadius.full),
      thickness: const WidgetStatePropertyAll(6),
    ),
    dividerColor: tokens.border,
    disabledColor: tokens.textDisabled,
    highlightColor: MekanColorPrimitives.withAlpha(tokens.textPrimary, 0.06),
    splashColor: MekanColorPrimitives.withAlpha(tokens.textPrimary, 0.10),
    hoverColor: MekanColorPrimitives.withAlpha(tokens.textPrimary, 0.06),
    focusColor: MekanColorPrimitives.withAlpha(tokens.accent, 0.10),
  );
}

/// Quick token access from [BuildContext].
extension MekanThemeX on BuildContext {
  ThemeData get mekanTheme => Theme.of(this);
  ColorScheme get mekanColorScheme => Theme.of(this).colorScheme;
  TextTheme get mekanText => Theme.of(this).textTheme;
  MekanThemeTokens get mekanTokens => MekanThemeTokens.of(this);

  MekanWindowClass get windowClass => MekanBreakpoints.windowClassOf(this);
  MekanLayoutMode get layoutMode => MekanBreakpoints.layoutModeOf(this);
}
