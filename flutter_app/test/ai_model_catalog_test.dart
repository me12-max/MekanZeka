import 'dart:convert';

import 'package:mekanzeka_app/features/ai_providers/data/ai_model_catalog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

Future<T> _with<T>(
  Future<http.Response> Function(http.Request) handler,
  Future<T> Function() body,
) =>
    http.runWithClient(body, () => MockClient(handler));

void main() {
  test('rejects an empty API key without any request', () {
    expect(
      () => AiModelCatalog.list(providerId: 'openai', apiKey: '  '),
      throwsArgumentError,
    );
  });

  test('unknown provider is unsupported', () {
    expect(
      () => AiModelCatalog.list(providerId: 'nope', apiKey: 'k'),
      throwsUnsupportedError,
    );
  });

  group('openai', () {
    test('follows pagination, hides non-chat families, dedupes, sorts',
        () async {
      final seenAfter = <String?>[];
      final models = await _with(
        (req) async {
          expect(req.headers['Authorization'], 'Bearer sk-test');
          final after = req.url.queryParameters['after'];
          seenAfter.add(after);
          if (after == null) {
            return _json({
              'has_more': true,
              'data': [
                {'id': 'gpt-b'},
                {'id': 'text-embedding-3-small'},
                {'id': 'whisper-1'},
              ],
            });
          }
          return _json({
            'has_more': false,
            'data': [
              {'id': 'gpt-a'},
              {'id': 'gpt-b'}, // duplicate
              {'id': 'dall-e-3'},
            ],
          });
        },
        () => AiModelCatalog.list(providerId: 'openai', apiKey: ' sk-test '),
      );
      expect(seenAfter, [null, 'whisper-1']);
      expect(models.map((m) => m.value), ['gpt-a', 'gpt-b']);
      expect(models.every((m) => m.providerId == 'openai'), isTrue);
    });

    test('maps HTTP errors to a readable message with the provider detail',
        () async {
      await expectLater(
        _with(
          (_) async => _json({
            'error': {'message': 'Incorrect API key'},
          }, 401),
          () => AiModelCatalog.list(providerId: 'openai', apiKey: 'bad'),
        ),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            allOf(contains('OpenAI'), contains('401'), contains('Incorrect API key')),
          ),
        ),
      );
    });

    test('non-object JSON is a FormatException', () async {
      await expectLater(
        _with(
          (_) async => _json([1, 2, 3]),
          () => AiModelCatalog.list(providerId: 'openai', apiKey: 'k'),
        ),
        throwsFormatException,
      );
    });
  });

  group('anthropic', () {
    test('uses display_name, version header and after_id pagination',
        () async {
      final afterIds = <String?>[];
      final models = await _with(
        (req) async {
          expect(req.headers['x-api-key'], 'k');
          expect(req.headers['anthropic-version'], isNotEmpty);
          final after = req.url.queryParameters['after_id'];
          afterIds.add(after);
          if (after == null) {
            return _json({
              'has_more': true,
              'last_id': 'm1',
              'data': [
                {'id': 'm1', 'display_name': 'Zeta'},
              ],
            });
          }
          return _json({
            'has_more': false,
            'data': [
              {'id': 'm2', 'display_name': 'Alpha'},
              {'id': 'm3'},
            ],
          });
        },
        () => AiModelCatalog.list(providerId: 'anthropic', apiKey: 'k'),
      );
      expect(afterIds, [null, 'm1']);
      expect(models.map((m) => m.label), ['Alpha', 'm3', 'Zeta']);
    });
  });

  group('gemini', () {
    test('keeps only generateContent models, strips prefix, applies denylist',
        () async {
      final models = await _with(
        (req) async {
          expect(req.headers['x-goog-api-key'], 'k');
          expect(req.url.queryParameters.containsKey('key'), isFalse,
              reason: 'API key must not travel in the URL');
          return _json({
            'models': [
              {
                'name': 'models/chat-1',
                'displayName': 'Chat 1',
                'supportedGenerationMethods': ['generateContent'],
                'inputTokenLimit': 1000,
                'outputTokenLimit': 200,
              },
              {
                'name': 'models/embed-1',
                'supportedGenerationMethods': ['embedContent'],
              },
              {
                'name': 'models/antigravity-x',
                'supportedGenerationMethods': ['generateContent'],
              },
            ],
          });
        },
        () => AiModelCatalog.list(providerId: 'gemini', apiKey: 'k'),
      );
      expect(models.map((m) => m.value), ['chat-1']);
      expect(models.single.contextWindow, 1000);
      expect(models.single.maxOutputTokens, 200);
    });
  });
}
