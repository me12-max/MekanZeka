import 'package:flutter/material.dart';

import '../foundation/colors.dart';

/// AetherOS Semantic — Generic Status Colors
///
/// Shared success / warning / danger / info used by banners, badges,
/// validation, and non-agent status indicators.
///
/// Dark values remain the default statics for backward compatibility.
/// Light values are available via [AetherLightStatus] and selected by
/// [buildAetherTheme] when brightness is light.
abstract final class AetherStatus {
  static const Color success = AetherColorPrimitives.green400;
  static const Color successContainer = AetherColorPrimitives.green100;
  static const Color onSuccess = AetherColorPrimitives.neutral1000;

  static const Color warning = AetherColorPrimitives.amber400;
  static const Color warningContainer = AetherColorPrimitives.amber100;
  static const Color onWarning = AetherColorPrimitives.neutral0;

  static const Color danger = AetherColorPrimitives.red400;
  static const Color dangerContainer = AetherColorPrimitives.red100;
  static const Color onDanger = AetherColorPrimitives.neutral1000;

  static const Color info = AetherColorPrimitives.blue400;
  static const Color infoContainer = AetherColorPrimitives.blue100;
  static const Color onInfo = AetherColorPrimitives.neutral1000;

  static const Color neutral = AetherColorPrimitives.neutral700;
  static const Color neutralContainer = AetherColorPrimitives.neutral250;
  static const Color onNeutral = AetherColorPrimitives.neutral1000;

  static const Color disabled = AetherColorPrimitives.neutral600;
}

/// Light-theme status colors (plan: success #16845B, warning #A86400,
/// danger #C63737, info #2463C8). Always pair color with icon + text.
abstract final class AetherLightStatus {
  static const Color success = AetherColorPrimitives.lightSuccess;
  static const Color successContainer =
      AetherColorPrimitives.lightSuccessContainer;
  static const Color onSuccess = AetherColorPrimitives.neutral1000;

  static const Color warning = AetherColorPrimitives.lightWarning;
  static const Color warningContainer =
      AetherColorPrimitives.lightWarningContainer;
  static const Color onWarning = AetherColorPrimitives.neutral1000;

  static const Color danger = AetherColorPrimitives.lightDanger;
  static const Color dangerContainer =
      AetherColorPrimitives.lightDangerContainer;
  static const Color onDanger = AetherColorPrimitives.neutral1000;

  static const Color info = AetherColorPrimitives.lightInfo;
  static const Color infoContainer = AetherColorPrimitives.lightInfoContainer;
  static const Color onInfo = AetherColorPrimitives.neutral1000;

  static const Color neutral = AetherColorPrimitives.lightTextSecondary;
  static const Color neutralContainer = AetherColorPrimitives.lightElevated;
  static const Color onNeutral = AetherColorPrimitives.lightTextPrimary;

  static const Color disabled = AetherColorPrimitives.lightTextDisabled;
}
