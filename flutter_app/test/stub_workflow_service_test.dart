import 'package:mekanzeka_app/application/services/workflow_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late StubWorkflowService wf;

  setUp(() => wf = StubWorkflowService());

  test('start then list contains workflow', () async {
    final r = await wf.start(name: 'demo');
    expect(r.workflowId, startsWith('stub-wf-'));
    final list = await wf.list();
    expect(list, isNotEmpty);
    expect(list.first.workflowId, r.workflowId);
    expect(list.first.status, 'running');
  });

  test('getStatus unknown is safe', () async {
    final s = await wf.getStatus('missing');
    expect(s.status, 'unknown');
  });
}
