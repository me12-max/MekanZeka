import 'package:mekanzeka_app/application/services/remote_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late StubRemoteService remote;

  setUp(() => remote = StubRemoteService());

  test('clusterStatus healthy local node', () async {
    final s = await remote.clusterStatus();
    expect(s.health, 'Healthy');
    expect(s.nodes, isNotEmpty);
  });

  test('registerNode echoes address', () async {
    final r = await remote.registerNode(address: '10.0.0.2');
    expect(r.address, '10.0.0.2');
    expect(r.status, 'registered');
  });

  test('runtimeInfo isRunning', () async {
    final i = await remote.runtimeInfo();
    expect(i.isRunning, isTrue);
    expect(i.backend, 'stub');
  });

  test('isReady true', () async {
    expect(await remote.isReady(), isTrue);
  });
}
