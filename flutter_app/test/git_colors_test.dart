
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/l10n/app_localizations.dart';
import 'package:mekanzeka_app/ui/design/mekan_theme.dart';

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
            color = MekanGit.colorOfFor(context, MekanGitChange.added);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(color, MekanGit.addedLight);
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
            color = MekanGit.colorOfFor(context, MekanGitChange.added);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(color, MekanGit.added);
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
              MekanGit.diffLineColor(context, '+foo'),
              MekanGit.addedLight,
            );
            expect(
              MekanGit.diffLineColor(context, '-bar'),
              MekanGit.deletedLight,
            );
            return const SizedBox();
          },
        ),
      ),
    );
  });
}
