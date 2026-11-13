// ============================================================
// flutter_app/lib/screens/files_screen.dart
//
// Dosyalar — agent'ların ve terminalin çalıştığı çalışma alanı
// ({docDir}/workspace). Gezin, metin dosyası görüntüle/düzenle, oluştur,
// yeniden adlandır, sil; dışarıdan içe, metin dosyasını dışarı aktar.
//
// Güvenlik sınırı Rust'tadır: çalışma alanı dışına çıkılamaz, `.git`
// değiştirilemez, kök silinemez. Silme geri alınamaz → onay sorulur.
// Dosya, sen açtıktan sonra değiştiyse (ör. bir agent yazdıysa) kaydederken
// çakışma uyarısı çıkar; agent'ın yazdığı sessizce ezilmez.
// ============================================================


import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../l10n/app_localizations.dart';
import '../../../ui/widgets/aether_state_views.dart';

import '../../../application/service_scope.dart';
import '../../../core/app_error.dart';
import '../../../ui/design/aether_theme.dart';
import '../domain/files_format.dart';
import '../../../ui/widgets/load_error_banner.dart';
import '../../../src/rust/api/aetheros.dart' as rust;

import '../../../core/app_log.dart';
import 'file_editor_screen.dart';
export 'file_editor_screen.dart';
class FilesScreen extends StatefulWidget {
  const FilesScreen({super.key});

  @override
  State<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends State<FilesScreen> {
  final _banner = LoadErrorBanner();
  String _dir = '';
  List<rust.WsItem> _items = const [];
  bool _loading = true;
  bool _showHidden = false;
  String? _root;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _banner.attach(context);
  }

  @override
  void initState() {
    super.initState();
    _load();
    ServiceScope.read(context).workspace.rootPath().then((r) {
      if (mounted) setState(() => _root = r);
    }).catchError((Object e, StackTrace st) {
      AppLog.warn('Workspace kökü alınamadı', e, st);
    });
  }

  @override
  void dispose() {
    _banner.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    try {
      final items = await ServiceScope.read(context).workspace.listDirectory(_dir, includeHidden: _showHidden);
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
      _banner.clear();
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      _banner.report(e, onRetry: _load);
    }
  }

  void _open(String dir) {
    setState(() => _dir = dir);
    _load();
  }

  void _toast(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: error ? AetherStatus.danger : null,
      ));
  }

  Future<String?> _askName(String title, {String initial = '', String ok = 'Tamam'}) {
    final ctrl = TextEditingController(text: initial);
    String? err;
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: AetherThemeTokens.of(context).panel,
          title: Text(title),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            decoration: InputDecoration(errorText: err, hintText: context.l10n.nameHint),
            onSubmitted: (_) {
              final e = validateEntryName(ctrl.text);
              if (e != null) {
                setS(() => err = e);
              } else {
                Navigator.pop(ctx, ctrl.text.trim());
              }
            },
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(context.l10n.dialogDismiss)),
            FilledButton(
              onPressed: () {
                final e = validateEntryName(ctrl.text);
                if (e != null) {
                  setS(() => err = e);
                } else {
                  Navigator.pop(ctx, ctrl.text.trim());
                }
              },
              child: Text(ok),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _create({required bool isDir}) async {
    final name = await _askName(isDir ? 'Yeni klasör' : 'Yeni dosya', ok: 'Oluştur');
    if (name == null || !mounted) return;
    final ws = ServiceScope.of(context).workspace;
    try {
      await ws.createEntry(joinPath(_dir, name), isDir: isDir);
      await _load();
      if (!isDir && mounted) await _openFile(joinPath(_dir, name));
    } catch (e) {
      if (mounted) _toast(userFacingError(e, context.l10n), error: true);
    }
  }

  Future<void> _rename(rust.WsItem item) async {
    final name = await _askName('Yeniden adlandır', initial: item.name, ok: 'Kaydet');
    if (name == null || name == item.name || !mounted) return;
    final ws = ServiceScope.of(context).workspace;
    try {
      await ws.renameEntry(item.path, joinPath(parentOf(item.path), name));
      await _load();
    } catch (e) {
      if (mounted) _toast(userFacingError(e, context.l10n), error: true);
    }
  }

  Future<void> _delete(rust.WsItem item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AetherThemeTokens.of(context).panel,
        title: Text(item.isDir ? 'Klasör silinsin mi?' : 'Dosya silinsin mi?'),
        content: Text(
          item.isDir
              ? "'${item.name}' ve içindeki her şey silinecek. Bu geri alınamaz."
              : "'${item.name}' silinecek. Bu geri alınamaz.",
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.l10n.dialogDismiss)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AetherStatus.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.l10n.delete),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final ws = ServiceScope.of(context).workspace;
    try {
      await ws.deleteEntry(item.path);
      await _load();
    } catch (e) {
      if (mounted) _toast(userFacingError(e, context.l10n), error: true);
    }
  }

  Future<void> _import() async {
    try {
      final result = await FilePicker.platform.pickFiles(allowMultiple: true);
      if (result == null || !mounted) return;
      // await'lerden önce al: döngüde context kullanılmaz.
      final ws = ServiceScope.of(context).workspace;
      final l10n = context.l10n;
      // Var olan adlar (gizliler dahil) — üzerine yazmamak için.
      final existing = (await ws.listDirectory(_dir, includeHidden: true))
          .map((i) => i.name)
          .toList();
      var done = 0;
      final failed = <String>[];
      for (final f in result.files) {
        final src = f.path;
        if (src == null) {
          failed.add(f.name);
          continue;
        }
        final name = uniqueName(existing, f.name);
        try {
          await ws.importFile(sourcePath: src, destDir: _dir, fileName: name);
          existing.add(name);
          done++;
        } catch (e) {
          failed.add('${f.name}: ${userFacingError(e, l10n)}');
        }
      }
      await _load();
      if (!mounted) return;
      if (failed.isEmpty) {
        _toast('$done dosya içe aktarıldı.');
      } else {
        _toast('$done aktarıldı, ${failed.length} hata: ${failed.first}', error: true);
      }
    } catch (e) {
      if (mounted) _toast(userFacingError(e, context.l10n), error: true);
    }
  }

  Future<void> _openFile(String path) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => FileEditorScreen(path: path)),
    );
    if (mounted) _load();
  }

  void _showAddSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AetherThemeTokens.of(context).panel,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.note_add_outlined),
            title: Text(context.l10n.newFile),
            onTap: () {
              Navigator.pop(ctx);
              _create(isDir: false);
            },
          ),
          ListTile(
            leading: const Icon(Icons.create_new_folder_outlined),
            title: Text(context.l10n.newFolder),
            onTap: () {
              Navigator.pop(ctx);
              _create(isDir: true);
            },
          ),
          ListTile(
            leading: const Icon(Icons.file_download_outlined),
            title: Text(context.l10n.importFromDevice),
            subtitle: Text(context.l10n.importFromDeviceHint),
            onTap: () {
              Navigator.pop(ctx);
              _import();
            },
          ),
        ]),
      ),
    );
  }

  IconData _icon(rust.WsItem i) => switch (kindOf(i.name, isDir: i.isDir)) {
        FileKind.folder => Icons.folder,
        FileKind.code => Icons.code,
        FileKind.data => Icons.data_object,
        FileKind.image => Icons.image_outlined,
        FileKind.text => Icons.description_outlined,
        FileKind.other => Icons.insert_drive_file_outlined,
      };

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _dir.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _open(parentOf(_dir));
      },
      child: Scaffold(
        backgroundColor: AetherThemeTokens.of(context).canvas,
        appBar: AppBar(
          title: Text(context.l10n.files),
          actions: [
            IconButton(
              icon: Icon(_showHidden ? Icons.visibility : Icons.visibility_off_outlined),
              tooltip: _showHidden ? 'Gizlileri gizle' : 'Gizlileri göster',
              onPressed: () {
                setState(() => _showHidden = !_showHidden);
                _load();
              },
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: context.l10n.refresh,
              onPressed: _load,
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _showAddSheet,
          icon: const Icon(Icons.add),
          label: Text(context.l10n.add),
        ),
        body: Column(children: [
          _Crumbs(path: _dir, onTap: _open),
          const Divider(height: 1),
          LoadErrorBannerView(banner: _banner),
          Expanded(
            child: _loading && _items.isEmpty
                ? const AetherLoadingView()
                : RefreshIndicator(
                    onRefresh: _load,
                    child: _items.isEmpty
                        ? ListView(children: [_EmptyHint(root: _root, atRoot: _dir.isEmpty)])
                        : ListView.separated(
                            padding: const EdgeInsets.only(bottom: 88),
                            itemCount: _items.length + (_dir.isEmpty ? 1 : 0),
                            separatorBuilder: (_, __) => const Divider(height: 1),
                            itemBuilder: (_, i) {
                              if (_dir.isEmpty && i == _items.length) {
                                return _EmptyHint(root: _root, atRoot: true, compact: true);
                              }
                              final item = _items[i];
                              return ListTile(
                                leading: Icon(
                                  _icon(item),
                                  color: item.isDir ? AetherStatus.warning : AetherAdaptive.secondary,
                                ),
                                title: Text(
                                  item.name,
                                  style: TextStyle(
                                    color: item.hidden ? AetherAdaptive.tertiary : null,
                                  ),
                                ),
                                subtitle: item.isDir
                                    ? null
                                    : Text(formatSize(item.size),
                                        style: const TextStyle(color: AetherAdaptive.tertiary, fontSize: 12)),
                                onTap: () => item.isDir ? _open(item.path) : _openFile(item.path),
                                trailing: PopupMenuButton<String>(
                                  onSelected: (v) {
                                    if (v == 'rename') _rename(item);
                                    if (v == 'delete') _delete(item);
                                  },
                                  itemBuilder: (_) => [
                                    PopupMenuItem(value: 'rename', child: Text(context.l10n.rename)),
                                    PopupMenuItem(value: 'delete', child: Text(context.l10n.delete)),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
          ),
        ]),
      ),
    );
  }
}

class _Crumbs extends StatelessWidget {
  final String path;
  final ValueChanged<String> onTap;
  const _Crumbs({required this.path, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final crumbs = breadcrumbs(path);
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AetherSpacing.md),
        children: [
          for (var i = 0; i < crumbs.length; i++) ...[
            if (i > 0) const Icon(Icons.chevron_right, size: 18, color: AetherAdaptive.tertiary),
            TextButton(
              onPressed: i == crumbs.length - 1 ? null : () => onTap(crumbs[i].path),
              child: Text(
                crumbs[i].label,
                style: TextStyle(
                  color: i == crumbs.length - 1 ? null : AetherAccent.primary,
                  fontWeight: i == crumbs.length - 1 ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  final String? root;
  final bool atRoot;
  final bool compact;
  const _EmptyHint({required this.root, required this.atRoot, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final hint = atRoot
        ? "Agent'lar ve Terminal bu klasörde çalışır. Agent'a dosya vermek için "
          "'Ekle → Cihazdan içe aktar' ile kopyala, sonra hedefte göreli yolla anlat: "
          "\"notlar.txt dosyasını oku\"."
          "${root == null ? '' : '\n\n$root'}"
        : null;

    if (compact) {
      return Padding(
        padding: const EdgeInsets.all(AetherSpacing.lg),
        child: Text(
          hint ?? 'Bu klasör boş.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AetherAdaptive.tertiary, fontSize: 12),
        ),
      );
    }

    return AetherEmptyView(
      icon: Icons.folder_open_outlined,
      title: context.l10n.folderEmpty,
      message: hint,
    );
  }
}

// ── Metin dosyası görüntüleyici / düzenleyici ─────────────────
