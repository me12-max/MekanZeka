import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/ui/shell/responsive.dart';
import 'package:mekanzeka_app/ui/design/foundation/breakpoints.dart'
    show MekanBreakpoints;

void main() {
  test('layoutModeForWidth breakpoints', () {
    expect(layoutModeForWidth(360), MekanLayoutMode.mobile);
    expect(layoutModeForWidth(390), MekanLayoutMode.mobile);
    expect(layoutModeForWidth(599), MekanLayoutMode.mobile);
    expect(layoutModeForWidth(600), MekanLayoutMode.tablet);
    expect(layoutModeForWidth(768), MekanLayoutMode.tablet);
    expect(layoutModeForWidth(899), MekanLayoutMode.tablet);
    expect(layoutModeForWidth(900), MekanLayoutMode.workbench);
    expect(layoutModeForWidth(1024), MekanLayoutMode.workbench);
    expect(layoutModeForWidth(1199), MekanLayoutMode.workbench);
    expect(layoutModeForWidth(1200), MekanLayoutMode.wideWorkbench);
    expect(layoutModeForWidth(1440), MekanLayoutMode.wideWorkbench);
    expect(layoutModeForWidth(1920), MekanLayoutMode.wideWorkbench);
  });

  test('chrome visibility flags', () {
    expect(MekanLayoutMode.mobile.showActivityBar, isFalse);
    expect(MekanLayoutMode.mobile.showPrimarySidebar, isFalse);
    expect(MekanLayoutMode.mobile.useMobileNav, isTrue);

    expect(MekanLayoutMode.tablet.showActivityBar, isTrue);
    expect(MekanLayoutMode.tablet.showPrimarySidebar, isTrue);
    expect(MekanLayoutMode.tablet.showSecondarySidebar, isTrue);

    expect(MekanLayoutMode.workbench.showSecondarySidebar, isTrue);
    expect(MekanLayoutMode.wideWorkbench.showSecondarySidebar, isTrue);
  });

  test('MekanBreakpoints thresholds match shell helper', () {
    expect(MekanBreakpoints.compactMax, 600);
    expect(MekanBreakpoints.mediumMax, 900);
    expect(MekanBreakpoints.expandedMax, 1200);
  });

  test('tablette ikisi birden istenirse agent kazanır, düzenleyici korunur', () {
    final t = effectiveSidebars(
      MekanLayoutMode.tablet,
      primaryVisible: true,
      secondaryVisible: true,
    );
    expect(t.secondary, isTrue);
    expect(t.primary, isFalse);

    final onlyPrimary = effectiveSidebars(
      MekanLayoutMode.tablet,
      primaryVisible: true,
      secondaryVisible: false,
    );
    expect(onlyPrimary.primary, isTrue);
    expect(onlyPrimary.secondary, isFalse);

    final desktop = effectiveSidebars(
      MekanLayoutMode.workbench,
      primaryVisible: true,
      secondaryVisible: true,
    );
    expect(desktop.primary && desktop.secondary, isTrue);

    final mobile = effectiveSidebars(
      MekanLayoutMode.mobile,
      primaryVisible: true,
      secondaryVisible: true,
    );
    // Mobilde kalıcı kenar çubuğu yok (çekmece kullanılır); ikinci panel de
    // yalnızca çekmece olarak açılır.
    expect(mobile.primary, isFalse);
    expect(mobile.secondary, isFalse);
  });
}
