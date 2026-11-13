import 'package:flutter/widgets.dart';

import '../../application/application.dart';
import '../../state/app_state.dart';

/// Riverpod `select` benzeri, mevcut [AetherApplication] üzerinde çalışır.
///
/// [selector] ile seçilen değer değişmediği sürece [builder] yeniden çalışmaz.
/// Seçilen değer `==` ile karşılaştırılır; AppState dilimleri değişmez
/// (immutable) olduğundan kayıt (record) kullanmak güvenlidir:
///
/// ```dart
/// AppStateSelector<(GitState, ProblemsState)>(
///   app: app,
///   selector: (s) => (s.git, s.problems),
///   builder: (context, state) => AetherStatusBar(state: state),
/// )
/// ```
///
/// [builder] her zaman güncel tam [AppState]'i alır; yalnızca *ne zaman*
/// yeniden çizileceği seçiciyle sınırlanır. Bu yüzden seçici, builder'ın
/// okuduğu tüm dilimleri kapsamalıdır.
///
/// [watchRevision] true ise, `AetherApplication.touch()` (ör. editör "dirty"
/// göstergesi) da yeniden çizimi tetikler.
class AppStateSelector<T> extends StatefulWidget {
  const AppStateSelector({
    super.key,
    required this.app,
    required this.selector,
    required this.builder,
    this.watchRevision = false,
  });

  final AetherApplication app;
  final T Function(AppState state) selector;
  final Widget Function(BuildContext context, AppState state) builder;
  final bool watchRevision;

  @override
  State<AppStateSelector<T>> createState() => _AppStateSelectorState<T>();
}

class _AppStateSelectorState<T> extends State<AppStateSelector<T>> {
  late T _selected;
  late int _revision;

  @override
  void initState() {
    super.initState();
    _snapshot();
    widget.app.addListener(_onState);
  }

  @override
  void didUpdateWidget(AppStateSelector<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.app, widget.app)) {
      oldWidget.app.removeListener(_onState);
      widget.app.addListener(_onState);
    }
    _snapshot();
  }

  @override
  void dispose() {
    widget.app.removeListener(_onState);
    super.dispose();
  }

  void _snapshot() {
    _selected = widget.selector(widget.app.state);
    _revision = widget.app.revision;
  }

  void _onState(AppState state) {
    if (!mounted) return;
    final next = widget.selector(state);
    final revisionChanged =
        widget.watchRevision && widget.app.revision != _revision;
    if (next == _selected && !revisionChanged) return;
    setState(_snapshot);
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, widget.app.state);
}
