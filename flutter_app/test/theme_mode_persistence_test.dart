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
}
