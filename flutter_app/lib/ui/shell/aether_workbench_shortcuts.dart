part of 'aether_workbench.dart';

/// Shell klavye kısayolları: [Keymap]'ten (varsayılanlar + kullanıcı
/// özelleştirmeleri) üretilir; elle yazılmış ikinci bir tablo yoktur.
/// Esc (kaplamayı kapat) sabittir, yapılandırılamaz.
Map<ShortcutActivator, VoidCallback> workbenchShortcutBindings({
  required void Function(String commandId) run,
  required VoidCallback onEscapeOverlay,
  Keymap? keymap,
}) {
  final map = <ShortcutActivator, VoidCallback>{};
  for (final a in (keymap ?? Keymap.build()).activators()) {
    final act = activatorFor(a.chord);
    if (act == null) continue;
    final id = a.commandId;
    map[act] = () => run(id);
  }
  map[const SingleActivator(LogicalKeyboardKey.escape)] = onEscapeOverlay;
  return map;
}
