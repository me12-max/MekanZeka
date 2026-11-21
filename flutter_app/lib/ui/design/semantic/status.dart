import 'package:flutter/material.dart';

import '../foundation/colors.dart';

/// MekanZeka Semantic — Generic Status Colors
///
/// Shared success / warning / danger / info used by banners, badges,
/// validation, and non-agent status indicators.
///
/// Dark values remain the default statics for backward compatibility.
/// Light values are available via [MekanLightStatus] and selected by
/// [buildMekanTheme] when brightness is light.
abstract final class MekanStatus {
  static const Color success = MekanColorPrimitives.green400;
  static const Color successContainer = MekanColorPrimitives.green100;
  static const Color onSuccess = MekanColorPrimitives.neutral1000;

  static const Color warning = MekanColorPrimitives.amber400;
  static const Color warningContainer = MekanColorPrimitives.amber100;
  static const Color onWarning = MekanColorPrimitives.neutral0;

  static const Color danger = MekanColorPrimitives.red400;
  static const Color dangerContainer = MekanColorPrimitives.red100;
  static const Color onDanger = MekanColorPrimitives.neutral1000;

  static const Color info = MekanColorPrimitives.blue400;
  static const Color infoContainer = MekanColorPrimitives.blue100;
  static const Color onInfo = MekanColorPrimitives.neutral1000;

  static const Color neutral = MekanColorPrimitives.neutral700;
  static const Color neutralContainer = MekanColorPrimitives.neutral250;
  static const Color onNeutral = MekanColorPrimitives.neutral1000;

  static const Color disabled = MekanColorPrimitives.neutral600;
}

/// Light-theme status colors (plan: success #16845B, warning #A86400,
/// danger #C63737, info #2463C8). Always pair color with icon + text.
abstract final class MekanLightStatus {
  static const Color success = MekanColorPrimitives.lightSuccess;
  static const Color successContainer =
      MekanColorPrimitives.lightSuccessContainer;
  static const Color onSuccess = MekanColorPrimitives.neutral1000;

  static const Color warning = MekanColorPrimitives.lightWarning;
  static const Color warningContainer =
      MekanColorPrimitives.lightWarningContainer;
  static const Color onWarning = MekanColorPrimitives.neutral1000;

  static const Color danger = MekanColorPrimitives.lightDanger;
  static const Color dangerContainer =
      MekanColorPrimitives.lightDangerContainer;
  static const Color onDanger = MekanColorPrimitives.neutral1000;

  static const Color info = MekanColorPrimitives.lightInfo;
  static const Color infoContainer = MekanColorPrimitives.lightInfoContainer;
  static const Color onInfo = MekanColorPrimitives.neutral1000;

  static const Color neutral = MekanColorPrimitives.lightTextSecondary;
  static const Color neutralContainer = MekanColorPrimitives.lightElevated;
  static const Color onNeutral = MekanColorPrimitives.lightTextPrimary;

  static const Color disabled = MekanColorPrimitives.lightTextDisabled;
}
