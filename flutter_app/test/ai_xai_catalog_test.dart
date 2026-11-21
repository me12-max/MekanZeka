import 'package:flutter_test/flutter_test.dart';
import 'package:mekanzeka_app/features/ai_providers/data/ai_provider_service.dart';

void main() {
  test('xai provider is registered in catalog metadata', () {
    final xai = aiProviders.where((p) => p.id == 'xai');
    expect(xai.length, 1);
    final p = xai.first;
    expect(p.needsApiKey, isTrue);
    expect(p.defaultBaseUrl, contains('api.x.ai'));
    expect(p.helpUrl, contains('x.ai'));
  });
}
