import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/editor/editor_capabilities.dart';

void main() {
  group('EditorCapabilities.resolve', () {
    test('mobile disables multi-cursor and enables word wrap', () {
      final caps = EditorCapabilities.resolve(
        formFactor: EditorFormFactor.mobile,
        platform: TargetPlatform.android,
      );

      expect(caps.multiCursor, isFalse);
      expect(caps.keyboardPowerUser, isFalse);
      expect(caps.wordWrapDefault, isTrue);
      expect(caps.showLineNumbersDefault, isTrue); // mobilde de varsayılan açık
      expect(caps.density, 'comfortable');
      expect(caps.minTouchTarget, greaterThanOrEqualTo(48));
      expect(caps.compactChrome, isFalse);
    });

    test('iOS mobile matches android touch defaults', () {
      final caps = EditorCapabilities.resolve(
        formFactor: EditorFormFactor.mobile,
        platform: TargetPlatform.iOS,
      );

      expect(caps.multiCursor, isFalse);
      expect(caps.wordWrapDefault, isTrue);
      expect(caps.minTouchTarget, greaterThanOrEqualTo(48));
    });

    test('desktop workbench enables multi-cursor and dense chrome', () {
      final caps = EditorCapabilities.resolve(
        formFactor: EditorFormFactor.workbench,
        platform: TargetPlatform.macOS,
      );

      expect(caps.multiCursor, isTrue);
      expect(caps.keyboardPowerUser, isTrue);
      expect(caps.richFind, isTrue);
      expect(caps.wordWrapDefault, isFalse);
      expect(caps.showLineNumbersDefault, isTrue);
      expect(caps.density, 'standard');
      expect(caps.compactChrome, isTrue);
      expect(caps.minTouchTarget, lessThan(48));
    });

    test('wide workbench is desktop-like', () {
      final caps = EditorCapabilities.resolve(
        formFactor: EditorFormFactor.wideWorkbench,
        platform: TargetPlatform.windows,
      );

      expect(caps.multiCursor, isTrue);
      expect(caps.keyboardPowerUser, isTrue);
      expect(caps.showLineNumbersDefault, isTrue);
    });

    test('tablet on desktop OS gets multi-cursor', () {
      final caps = EditorCapabilities.resolve(
        formFactor: EditorFormFactor.tablet,
        platform: TargetPlatform.linux,
      );

      expect(caps.multiCursor, isTrue);
      expect(caps.richFind, isTrue);
      expect(caps.wordWrapDefault, isFalse);
    });

    test('tablet on android stays touch-primary (no multi-cursor)', () {
      final caps = EditorCapabilities.resolve(
        formFactor: EditorFormFactor.tablet,
        platform: TargetPlatform.android,
      );

      expect(caps.multiCursor, isFalse);
      expect(caps.keyboardPowerUser, isFalse);
    });

    test('accepts layout mode name strings from UI', () {
      final caps = EditorCapabilities.resolve(
        formFactor: 'mobile',
        platform: TargetPlatform.android,
      );
      expect(caps.wordWrapDefault, isTrue);
      expect(caps.multiCursor, isFalse);
    });
  });

  group('EditorCapabilities constants', () {
    test('desktop constant matches power-user profile', () {
      expect(EditorCapabilities.desktop.multiCursor, isTrue);
      expect(EditorCapabilities.desktop.keyboardPowerUser, isTrue);
      expect(EditorCapabilities.desktop.wordWrapDefault, isFalse);
    });

    test('mobile constant matches touch profile', () {
      expect(EditorCapabilities.mobile.multiCursor, isFalse);
      expect(EditorCapabilities.mobile.wordWrapDefault, isTrue);
      expect(EditorCapabilities.mobile.showLineNumbersDefault, isTrue);
    });

    test('equality', () {
      expect(EditorCapabilities.desktop, equals(EditorCapabilities.desktop));
      expect(
        EditorCapabilities.desktop,
        isNot(equals(EditorCapabilities.mobile)),
      );
    });
  });
}
