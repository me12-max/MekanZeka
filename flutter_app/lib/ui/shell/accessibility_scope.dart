import 'package:flutter/material.dart';

import '../design/foundation/accessibility.dart';

/// Provides [MekanAccessibility] resolved from MediaQuery to the subtree.
class AccessibilityScope extends InheritedWidget {
  const AccessibilityScope({
    super.key,
    required this.accessibility,
    required super.child,
  });

  final MekanAccessibility accessibility;

  static MekanAccessibility of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<AccessibilityScope>();
    return scope?.accessibility ?? MekanAccessibility.of(context);
  }

  @override
  bool updateShouldNotify(AccessibilityScope oldWidget) =>
      accessibility != oldWidget.accessibility;
}

/// Builds [AccessibilityScope] from current MediaQuery.
class AccessibilityHost extends StatelessWidget {
  const AccessibilityHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AccessibilityScope(
      accessibility: MekanAccessibility.of(context),
      child: child,
    );
  }
}
