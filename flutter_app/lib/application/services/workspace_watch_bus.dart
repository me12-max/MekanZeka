import 'dart:async';

import '../../api/aetheros_api.dart';
import '../../core/app_log.dart';
import 'workspace_service.dart';

/// Pushes filesystem events from Rust [workspace_watch_drain] into a Dart stream.
///
/// This is an event pump (short drain interval), not content polling.
/// Primary external-change path for the workbench.
class WorkspaceWatchBus {
  WorkspaceWatchBus({
    this.drainInterval = const Duration(milliseconds: 250),
    this.maxEventsPerDrain = 64,
  });

  final Duration drainInterval;
  final int maxEventsPerDrain;

  final _controller = StreamController<WorkspaceChangeEvent>.broadcast();
  Timer? _timer;
  bool _running = false;
  bool _watchUnavailable = false;
  bool _draining = false;
  int _drainFailures = 0;

  /// Art arda bu kadar boşaltma hatasından sonra izleyici yeniden başlatılır.
  static const _restartAfterFailures = 5;

  Stream<WorkspaceChangeEvent> get events => _controller.stream;

  Future<void> start() async {
    if (_running) return;
    _running = true;
    try {
      await AetherApi.workspaceWatchStart();
    } catch (e) {
      // Expected when watch feature is off or backend not ready.
      _watchUnavailable = true;
      AppLog.warn('[WorkspaceWatchBus] izleyici başlatılamadı', e);
    }
    _timer = Timer.periodic(drainInterval, (_) => _tick());
  }

  Future<void> _tick() async {
    if (_controller.isClosed || _watchUnavailable || _draining) return;
    _draining = true;
    try {
      final hits = await AetherApi.workspaceWatchDrain(maxEvents: maxEventsPerDrain);
      for (final h in hits) {
        _controller.add(WorkspaceChangeEvent(
          path: h.path,
          kind: switch (h.kind) {
            'created' => WorkspaceChangeKind.created,
            'removed' => WorkspaceChangeKind.removed,
            'renamed' => WorkspaceChangeKind.renamed,
            _ => WorkspaceChangeKind.modified,
          },
          oldPath: h.oldPath,
        ));
      }
      _drainFailures = 0;
    } catch (e, st) {
      // Geçici bir boşaltma hatası izleyiciyi oturum boyunca kapatmamalı
      // (aksi halde Explorer dış değişiklikleri bir daha görmez). Art arda
      // hatada izleyiciyi yeniden başlat; yeniden başlatma da başarısızsa kapat.
      _drainFailures++;
      AppLog.fine('[WorkspaceWatchBus] boşaltma hatası ($_drainFailures)', e, st);
      if (_drainFailures >= _restartAfterFailures) {
        _drainFailures = 0;
        try {
          await AetherApi.workspaceWatchStart();
        } catch (e2, st2) {
          AppLog.warn('[WorkspaceWatchBus] yeniden başlatılamadı; kapatıldı', e2, st2);
          _watchUnavailable = true;
        }
      }
    } finally {
      _draining = false;
    }
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _running = false;
  }

  void dispose() {
    stop();
    _controller.close();
  }
}
