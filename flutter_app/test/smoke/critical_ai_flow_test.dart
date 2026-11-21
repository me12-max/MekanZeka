import 'package:mekanzeka_app/features/ai_providers/data/ai_provider_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Critical path contracts for AI providers.
///
/// Full `save` / `rehydrateFromStorage` require FRB + secure storage — covered
/// by the device checklist in README (section AI). Here we lock the
/// metadata and error-buffer contracts the UI depends on at boot.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('boot contract: cloud providers require key, ollama does not', () {
    for (final id in ['anthropic', 'openai', 'gemini']) {
      final p = aiProviderById(id);
      expect(p.needsApiKey, isTrue, reason: id);
      expect(p.modelOptions, isEmpty, reason: '$id must discover models at runtime');
    }
    final ollama = aiProviderById('ollama');
    expect(ollama.needsApiKey, isFalse);
    expect(ollama.needsBaseUrl, isTrue);
    expect(ollama.defaultBaseUrl, isNotEmpty);
  });

  test('rehydrate error buffer starts empty and is mutable list', () {
    AiProviderService.lastRehydrateErrors.clear();
    expect(AiProviderService.lastRehydrateErrors, isEmpty);
    AiProviderService.lastRehydrateErrors.add('AI provider rehydrate hatası (openai): boom');
    expect(
      AiProviderService.lastRehydrateErrors.any((e) => e.contains('openai')),
      isTrue,
    );
    AiProviderService.lastRehydrateErrors.clear();
  });

  test('unknown provider id falls back without throw', () {
    expect(() => aiProviderById('no-such-provider'), returnsNormally);
  });

  // ── Storage-side rehydrate akışı (FRB gerektirmez) ─────────────────────
  group('rehydrate storage contract', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      AiProviderService.lastRehydrateErrors.clear();
    });

    test('disabled provider has no config; enabled ollama round-trips prefs',
        () async {
      expect(await AiProviderService.loadConfig('ollama'), isNull);

      SharedPreferences.setMockInitialValues({
        'ai_enabled_ollama': true,
        'ai_baseurl_ollama': 'http://10.0.0.5:11434',
        'ai_model_ollama': 'qwen2.5',
      });
      final cfg = await AiProviderService.loadConfig('ollama');
      expect(cfg, isNotNull);
      expect(cfg!.baseUrl, 'http://10.0.0.5:11434');
      expect(cfg.model, 'qwen2.5');
      expect(cfg.apiKey, isNull, reason: 'ollama never reads secure storage');
    });

    test('missing model pref falls back to provider default', () async {
      SharedPreferences.setMockInitialValues({'ai_enabled_ollama': true});
      final cfg = await AiProviderService.loadConfig('ollama');
      expect(cfg!.model, aiProviderById('ollama').defaultModel);
    });

    test('enabledProviderIds reflects only enabled providers', () async {
      SharedPreferences.setMockInitialValues({
        'ai_enabled_ollama': true,
        'ai_enabled_openai': false,
      });
      expect(await AiProviderService.enabledProviderIds(), ['ollama']);
    });

    test('rehydrate with nothing configured clears stale errors, no bridge call',
        () async {
      AiProviderService.lastRehydrateErrors.add('eski hata (openai)');
      await AiProviderService.rehydrateFromStorage();
      expect(AiProviderService.lastRehydrateErrors, isEmpty);
    });

    test('invalid configuration is rejected before touching the bridge',
        () async {
      await expectLater(
        AiProviderService.save(providerId: 'openai', apiKey: '  '),
        throwsArgumentError,
      );
      await expectLater(
        AiProviderService.setActive('no-such-provider'),
        throwsArgumentError,
      );
      await expectLater(
        AiProviderService.setActive('ollama'),
        throwsStateError,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('ai_enabled_openai'), isNull,
          reason: 'failed save must not leave a half-configured provider');
    });
  });
}
