import 'package:flutter/material.dart';

import '../../commands/mobile_chords.dart';
import '../../editor/editor_controller.dart';
import '../widgets/editor_accessory_bar.dart';
import 'mobile_nav_handle.dart';

/// Editör alanını sarar; yazılım klavyesi açık VE odak editörün içindeyken
/// klavyenin hemen üstünde [AetherEditorAccessoryBar] gösterir.
///
/// Odak koşulu: Bul alanı / arama kutusu gibi başka bir alana yazılırken çubuk
/// çıkmasın (Tab/ok gibi eylemler editöre gider, kafa karıştırırdı).
class AetherEditorAccessoryHost extends StatefulWidget {
  const AetherEditorAccessoryHost({
    super.key,
    required this.resolveController,
    required this.onRunCommand,
    required this.child,
  });

  /// Dokunma anında etkin editörün denetleyicisi (sekme değişse de günceldir).
  final EditorController? Function() resolveController;

  /// Kayıtlı bir komutu çalıştırır (ör. `editor.save`).
  final void Function(String commandId) onRunCommand;
  final Widget child;

  @override
  State<AetherEditorAccessoryHost> createState() =>
      _AetherEditorAccessoryHostState();
}

class _AetherEditorAccessoryHostState extends State<AetherEditorAccessoryHost> {
  /// Odak almaz; yalnızca altındaki herhangi bir düğüme odak gelince `hasFocus`.
  final _scope = FocusNode(
    debugLabel: 'EditorAccessoryScope',
    canRequestFocus: false,
    skipTraversal: true,
  );

  @override
  void initState() {
    super.initState();
    _scope.addListener(_onFocus);
  }

  void _onFocus() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _scope.removeListener(_onFocus);
    _scope.dispose();
    super.dispose();
  }

  void _onChord(MobileChord c) {
    final action = c.action;
    if (action != null) {
      widget.resolveController()?.runAction(action);
    } else {
      widget.onRunCommand(c.commandId!);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AetherKeyboardAware(
      builder: (context, keyboardOpen) => Column(
        children: [
          Expanded(child: Focus(focusNode: _scope, child: widget.child)),
          if (keyboardOpen && _scope.hasFocus)
            AetherEditorAccessoryBar(
              onInsert: (s) => widget.resolveController()?.insertAtCursor(s),
              onAction: (a) => widget.resolveController()?.runAction(a),
              onChord: _onChord,
            ),
        ],
      ),
    );
  }
}
