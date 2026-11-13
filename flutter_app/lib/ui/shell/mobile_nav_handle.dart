import 'package:flutter/material.dart';

import '../design/aether_theme.dart';

/// Mobil alt menünün (Explorer / Search / Git / Settings / Agent) üstündeki ince
/// tutamaç: dokununca menüyü gizler / geri açar. Menü gizliyken editöre ~56 dp
/// ek alan kalır; tutamaç (16 dp) her zaman erişilebilir kalır.
class AetherMobileNavHandle extends StatelessWidget {
  const AetherMobileNavHandle({
    super.key,
    required this.collapsed,
    required this.onToggle,
    this.height = 16,
  });

  final bool collapsed;
  final VoidCallback onToggle;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    return Semantics(
      button: true,
      label: collapsed ? 'Show bottom menu' : 'Hide bottom menu',
      child: InkWell(
        onTap: onToggle,
        child: Container(
          height: height,
          width: double.infinity,
          decoration: BoxDecoration(
            color: t.chrome,
            border: Border(top: BorderSide(color: t.border, width: 1)),
          ),
          child: Icon(
            collapsed
                ? Icons.keyboard_arrow_up_rounded
                : Icons.keyboard_arrow_down_rounded,
            size: 16,
            color: t.textTertiary,
          ),
        ),
      ),
    );
  }
}

/// Tutamak + (gizlenebilir) alt menü. Gizleme durumu [collapsed] ile paylaşılır
/// (komut paletinden de değiştirilebilsin diye).
class AetherCollapsibleNav extends StatelessWidget {
  const AetherCollapsibleNav({
    super.key,
    required this.collapsed,
    required this.child,
  });

  final ValueNotifier<bool> collapsed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: collapsed,
      builder: (context, isCollapsed, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AetherMobileNavHandle(
            collapsed: isCollapsed,
            onToggle: () => collapsed.value = !isCollapsed,
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 150),
            alignment: Alignment.topCenter,
            child: isCollapsed
                ? const SizedBox(width: double.infinity)
                : child,
          ),
        ],
      ),
    );
  }
}

/// Yazılım klavyesi açıkken `keyboardOpen` true verir. Scaffold gövdede
/// `viewInsets`i tükettiği için MediaQuery yerine doğrudan pencere ölçülerinden
/// okunur ve yalnızca değiştiğinde yeniden çizer.
class AetherKeyboardAware extends StatefulWidget {
  const AetherKeyboardAware({super.key, required this.builder});

  final Widget Function(BuildContext context, bool keyboardOpen) builder;

  @override
  State<AetherKeyboardAware> createState() => _AetherKeyboardAwareState();
}

class _AetherKeyboardAwareState extends State<AetherKeyboardAware>
    with WidgetsBindingObserver {
  bool _open = false;

  bool _read() => (View.maybeOf(context)?.viewInsets.bottom ?? 0) > 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _open = _read();
  }

  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final open = _read();
    if (open != _open) setState(() => _open = open);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _open);
}

/// Mobil alt bölge: sorun çubuğu + tutamaç + alt menü. Klavye açıkken hepsi
/// gizlenir (editöre alan kalsın); alt menü ayrıca [collapsed] ile elle gizlenir.
class AetherMobileBottomBars extends StatelessWidget {
  const AetherMobileBottomBars({
    super.key,
    required this.collapsed,
    required this.problemsBar,
    required this.nav,
  });

  final ValueNotifier<bool> collapsed;
  final Widget problemsBar;
  final Widget nav;

  @override
  Widget build(BuildContext context) {
    return AetherKeyboardAware(
      builder: (context, keyboardOpen) => keyboardOpen
          ? const SizedBox.shrink()
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                problemsBar,
                AetherCollapsibleNav(collapsed: collapsed, child: nav),
              ],
            ),
    );
  }
}
