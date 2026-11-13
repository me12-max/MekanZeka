import 'package:flutter_test/flutter_test.dart';

import 'package:aetheros_app/ui/shell/responsive.dart';
import 'package:aetheros_app/ui/design/foundation/breakpoints.dart'
    show AetherBreakpoints;

void main() {
  test('layoutModeForWidth breakpoints', () {
    expect(layoutModeForWidth(360), AetherLayoutMode.mobile);
    expect(layoutModeForWidth(390), AetherLayoutMode.mobile);
    expect(layoutModeForWidth(599), AetherLayoutMode.mobile);
    expect(layoutModeForWidth(600), AetherLayoutMode.tablet);
    expect(layoutModeForWidth(768), AetherLayoutMode.tablet);
    expect(layoutModeForWidth(899), AetherLayoutMode.tablet);
    expect(layoutModeForWidth(900), AetherLayoutMode.workbench);
    expect(layoutModeForWidth(1024), AetherLayoutMode.workbench);
    expect(layoutModeForWidth(1199), AetherLayoutMode.workbench);
    expect(layoutModeForWidth(1200), AetherLayoutMode.wideWorkbench);
    expect(layoutModeForWidth(1440), AetherLayoutMode.wideWorkbench);
    expect(layoutModeForWidth(1920), AetherLayoutMode.wideWorkbench);
  });

  test('chrome visibility flags', () {
    expect(AetherLayoutMode.mobile.showActivityBar, isFalse);
    expect(AetherLayoutMode.mobile.showPrimarySidebar, isFalse);
    expect(AetherLayoutMode.mobile.useMobileNav, isTrue);

    expect(AetherLayoutMode.tablet.showActivityBar, isTrue);
    expect(AetherLayoutMode.tablet.showPrimarySidebar, isTrue);
    expect(AetherLayoutMode.tablet.showSecondarySidebar, isTrue);

    expect(AetherLayoutMode.workbench.showSecondarySidebar, isTrue);
    expect(AetherLayoutMode.wideWorkbench.showSecondarySidebar, isTrue);
  });

  test('AetherBreakpoints thresholds match shell helper', () {
    expect(AetherBreakpoints.compactMax, 600);
    expect(AetherBreakpoints.mediumMax, 900);
    expect(AetherBreakpoints.expandedMax, 1200);
  });

  test('tablette ikisi birden istenirse agent kazanır, düzenleyici korunur', () {
    final t = effectiveSidebars(
      AetherLayoutMode.tablet,
      primaryVisible: true,
      secondaryVisible: true,
    );
    expect(t.secondary, isTrue);
    expect(t.primary, isFalse);

    final onlyPrimary = effectiveSidebars(
      AetherLayoutMode.tablet,
      primaryVisible: true,
      secondaryVisible: false,
    );
    expect(onlyPrimary.primary, isTrue);
    expect(onlyPrimary.secondary, isFalse);

    final desktop = effectiveSidebars(
      AetherLayoutMode.workbench,
      primaryVisible: true,
      secondaryVisible: true,
    );
    expect(desktop.primary && desktop.secondary, isTrue);

    final mobile = effectiveSidebars(
      AetherLayoutMode.mobile,
      primaryVisible: true,
      secondaryVisible: true,
    );
    // Mobilde kalıcı kenar çubuğu yok (çekmece kullanılır); ikinci panel de
    // yalnızca çekmece olarak açılır.
    expect(mobile.primary, isFalse);
    expect(mobile.secondary, isFalse);
  });
}
