import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/agent/agent_models.dart';
import 'package:mekanzeka_app/application/services/agent_service.dart';

void main() {
  test('IntentPreview.hasQuestion boş/boşluk soruyu yok sayar', () {
    expect(const IntentPreview().hasQuestion, isFalse);
    expect(const IntentPreview(question: '  ').hasQuestion, isFalse);
    expect(const IntentPreview(question: 'Hangi dosya?').hasQuestion, isTrue);
  });

  test('Stub servis niyet önizlemesi vermez (fail-open)', () async {
    expect(await StubAgentService().previewIntent('b.txt sil'), isNull);
  });
}
