import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aetheros_app/l10n/app_localizations.dart';
import 'package:aetheros_app/navigation/navigation_item.dart';
import 'package:aetheros_app/navigation/navigation_state.dart';
import 'package:aetheros_app/state/app_state.dart';
import 'package:aetheros_app/ui/design/foundation/icons.dart';
import 'package:aetheros_app/ui/shell/activity_bar.dart';

void main() {
  testWidgets('Activity Bar selects explorer and shows settings', (tester) async {
    final items = [
      const NavigationItem(
        id: BuiltInActivities.explorer,
        title: 'Explorer',
        icon: AetherIcons.files,
        order: 10,
      ),
      const NavigationItem(
        id: BuiltInActivities.search,
        title: 'Search',
        icon: AetherIcons.search,
        order: 20,
      ),
    ];
    var state = AppState(
      navigation: NavigationState(
        items: items,
        activeId: BuiltInActivities.explorer,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          locale: const Locale('tr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Row(
              children: [
                AetherActivityBar(
                  state: state,
                  onStateUpdate: (fn) {
                    state = fn(state);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.byIcon(AetherIcons.files), findsOneWidget);
    expect(find.byIcon(AetherIcons.search), findsOneWidget);
    expect(find.byIcon(AetherIcons.settings), findsOneWidget);

    await tester.tap(find.byIcon(AetherIcons.search));
    await tester.pump();
    expect(state.navigation.activeId, BuiltInActivities.search);
    expect(state.workbench.primarySidebarVisible, isTrue);
  });

  testWidgets('Agent düğmesi ikinci paneli açıp kapatır; tablette dosya paneli '
      'agent\'ı kapatır', (tester) async {
    tester.view.physicalSize = const Size(800, 900); // tablet
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const items = [
      NavigationItem(
        id: BuiltInActivities.explorer,
        title: 'Explorer',
        icon: AetherIcons.files,
        order: 10,
      ),
      NavigationItem(
        id: BuiltInActivities.agent,
        title: 'Agent',
        icon: AetherIcons.agent,
        order: 50,
      ),
    ];
    var state = const AppState(
      navigation: NavigationState(
        items: items,
        activeId: BuiltInActivities.explorer,
      ),
    );
    late StateSetter rebuild;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          locale: const Locale('tr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                rebuild = setState;
                return Row(
                  children: [
                    AetherActivityBar(
                      state: state,
                      onStateUpdate: (fn) => rebuild(() => state = fn(state)),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byIcon(AetherIcons.agent));
    await tester.pump();
    expect(state.workbench.secondarySidebarVisible, isTrue);
    // Agent'a basmak gezinme durumunu değiştirmez.
    expect(state.navigation.activeId, BuiltInActivities.explorer);

    await tester.tap(find.byIcon(AetherIcons.files));
    await tester.pump();
    expect(state.workbench.primarySidebarVisible, isTrue);
    expect(state.workbench.secondarySidebarVisible, isFalse,
        reason: 'tablette ikisi sığmaz');

    await tester.tap(find.byIcon(AetherIcons.agent));
    await tester.pump();
    await tester.tap(find.byIcon(AetherIcons.agent));
    await tester.pump();
    expect(state.workbench.secondarySidebarVisible, isFalse);
  });
}
