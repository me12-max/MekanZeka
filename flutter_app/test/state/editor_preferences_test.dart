import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/state/editor_state.dart';

void main() {
  group('EditorPreferences', () {
    test('defaults are null (follow capabilities)', () {
      const prefs = EditorPreferences.defaults;
      expect(prefs.wordWrap, isNull);
      expect(prefs.showLineNumbers, isNull);
    });

    test('copyWith sets and clears overrides', () {
      var prefs = const EditorPreferences();
      prefs = prefs.copyWith(wordWrap: true, showLineNumbers: false);
      expect(prefs.wordWrap, isTrue);
      expect(prefs.showLineNumbers, isFalse);

      prefs = prefs.copyWith(clearWordWrap: true);
      expect(prefs.wordWrap, isNull);
      expect(prefs.showLineNumbers, isFalse);

      prefs = prefs.copyWith(clearShowLineNumbers: true);
      expect(prefs.showLineNumbers, isNull);
    });

    test('json round-trip', () {
      const original = EditorPreferences(wordWrap: true, showLineNumbers: false);
      final restored = EditorPreferences.fromJson(original.toJson());
      expect(restored, equals(original));
    });

    test('empty json yields defaults', () {
      expect(EditorPreferences.fromJson(null), equals(const EditorPreferences()));
      expect(EditorPreferences.fromJson({}), equals(const EditorPreferences()));
    });
  });

  group('EditorState preferences persistence', () {
    test('preferences survive toJson/fromJson', () {
      const state = EditorState(
        preferences: EditorPreferences(wordWrap: true),
      );
      final roundTrip = EditorState.fromJson(state.toJson());
      expect(roundTrip.preferences.wordWrap, isTrue);
      expect(roundTrip.preferences.showLineNumbers, isNull);
    });

    test('legacy json without preferences still loads', () {
      final state = EditorState.fromJson(<String, dynamic>{
        'groups': <dynamic>[],
        'activeGroupIndex': 0,
        'splitDirection': 'horizontal',
      });
      expect(state.preferences, equals(const EditorPreferences()));
    });
  });
}
