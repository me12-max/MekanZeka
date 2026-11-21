import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/core/agent_capabilities.dart';
import 'package:mekanzeka_app/core/agent_capability_selection.dart';

void main() {
  setUp(AgentCapabilitySelection.reset);

  test('varsayılan seçim workbench varsayılanlarıdır', () {
    expect(AgentCapabilitySelection.shared, {...kDefaultWorkbenchCapabilities});
  });

  test('seçim "panel yeniden kurulsa" da korunur (aynı küme paylaşılır)', () {
    final first = AgentCapabilitySelection.shared..add('github_access');
    // Panelin State'i yeniden kurulunca aynı kümeyi alır.
    final second = AgentCapabilitySelection.shared;
    expect(identical(first, second), isTrue);
    expect(second.contains('github_access'), isTrue);
    expect(normalizeCapabilities(second), contains('github_access'));
  });

  test('reset varsayılana döndürür', () {
    AgentCapabilitySelection.shared.add('github_access');
    AgentCapabilitySelection.reset();
    expect(AgentCapabilitySelection.shared.contains('github_access'), isFalse);
  });
}
