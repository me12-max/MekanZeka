import 'package:flutter/material.dart';

import '../../application/services/agent_service.dart';
import '../../state/app_state.dart';
import '../design/aether_theme.dart';
import '../views/agent/agent_panel.dart';

class AetherSecondarySidebar extends StatelessWidget {
  const AetherSecondarySidebar({
    super.key,
    required this.state,
    required this.onStateUpdate,
    required this.agentService,
    this.maxWidth,
  });

  final AppState state;
  final void Function(AppState Function(AppState)) onStateUpdate;
  final AgentService agentService;

  /// Dar ekranda (tablet) panel genişliğinin üst sınırı.
  final double? maxWidth;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    var width = state.workbench.clampedSecondarySidebarWidth;
    if (maxWidth != null && width > maxWidth!) width = maxWidth!;
    return SizedBox(
      width: width,
      child: Container(
        color: t.sidebar,
        child: AgentPanel(
          state: state,
          agentService: agentService,
        ),
      ),
    );
  }
}
