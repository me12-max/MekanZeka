
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aetheros_app/l10n/app_localizations.dart';
import 'package:aetheros_app/ui/design/aether_theme.dart';

void main() {
  testWidgets('git added color uses lightSuccess under light theme', (tester) async {
    late Color color;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
        theme: ThemeData(
          brightness: Brightness.light,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF6558D3),
            brightness: Brightness.light,
          ),
        ),
        home: Builder(
          builder: (context) {
            expect(Theme.of(context).brightness, Brightness.light);
            color = AetherGit.colorOfFor(context, AetherGitChange.added);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(color, AetherGit.addedLight);
  });

  testWidgets('git added color uses green400 under dark theme', (tester) async {
    late Color color;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
        theme: ThemeData(
          brightness: Brightness.dark,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF6558D3),
            brightness: Brightness.dark,
          ),
        ),
        home: Builder(
          builder: (context) {
            expect(Theme.of(context).brightness, Brightness.dark);
            color = AetherGit.colorOfFor(context, AetherGitChange.added);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(color, AetherGit.added);
  });

  testWidgets('diff line color marks added and deleted (light)', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
        theme: ThemeData(
          brightness: Brightness.light,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF6558D3),
            brightness: Brightness.light,
          ),
        ),
        home: Builder(
          builder: (context) {
            expect(
              AetherGit.diffLineColor(context, '+foo'),
              AetherGit.addedLight,
            );
            expect(
              AetherGit.diffLineColor(context, '-bar'),
              AetherGit.deletedLight,
            );
            return const SizedBox();
          },
        ),
      ),
    );
  });
}
