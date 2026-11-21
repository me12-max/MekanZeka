import 'package:mekanzeka_app/application/services/audit_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late StubAuditService audit;

  setUp(() => audit = StubAuditService());

  test('listAll empty on stub', () async {
    expect(await audit.listAll(), isEmpty);
  });

  test('verifyChain returns structure', () async {
    final c = await audit.verifyChain();
    expect(c, isNotNull);
  });

  test('verifyAnchor returns structure', () async {
    final a = await audit.verifyAnchor('x');
    expect(a, isNotNull);
  });
}
