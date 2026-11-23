import 'package:mekanzeka_app/state/workbench_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('themeMode json roundtrip', () {
    const w = WorkbenchLayoutState(themeMode: 'dark');
    final restored = WorkbenchLayoutState.fromJson(w.toJson());
    expect(restored.themeMode, 'dark');
  });

  test('themeMode defaults to light', () {
    final restored = WorkbenchLayoutState.fromJson({});
    expect(restored.themeMode, 'light');
  });

  test('locale varsayılanı İngilizcedir', () {
    expect(const WorkbenchLayoutState().locale, 'en');
    expect(WorkbenchLayoutState.fromJson({}).locale, 'en');
  });

  test('locale json roundtrip ve eşitlik', () {
    const w = WorkbenchLayoutState(locale: 'tr');
    final restored = WorkbenchLayoutState.fromJson(w.toJson());
    expect(restored.locale, 'tr');
    expect(restored, w);
    expect(restored == const WorkbenchLayoutState(), isFalse);
    expect(w.copyWith(locale: 'en').locale, 'en');
  });

  test('desteklenmeyen locale İngilizceye düşer', () {
    expect(const WorkbenchLayoutState(locale: 'de').effectiveLocale, 'en');
    expect(const WorkbenchLayoutState(locale: 'tr').effectiveLocale, 'tr');
  });
}
