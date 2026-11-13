import 'dart:async';

import '../../editor/editor_document.dart';
import '../../src/rust/api/aetheros.dart' as rust;
import '../../state/problems_state.dart';
import '../../state/workspace_state.dart';
import 'lsp_models.dart';

/// Workspace operations boundary.
///
/// UI → WorkspaceService → AetherApi → FRB → workspace_core
abstract class WorkspaceService {
  WorkspaceState get state;
  Stream<WorkspaceState> get changes;

  Future<void> openFolder(String path);
  Future<void> refresh();
  Future<void> createFile(String relativePath);
  Future<void> createFolder(String relativePath);
  Future<void> rename(String path, String newName);
  Future<void> delete(String path);
  Future<void> move(String path, String newParentPath);

  Future<EditorDocument> openFile(String path);
  Future<SaveResult> save(EditorDocument document, {bool force = false});
  Future<List<String>> listFiles({String? query});
  Future<List<SearchHit>> search(String query, {String? include, String? exclude});

  /// Dosyanın sorunları (yerleşik söz dizimi denetimi + varsa LSP). Hata → boş.
  Future<List<ProblemItem>> problems(String path);

  /// Kaydedilmemiş editör metni için anlık sorunlar (diske dokunmaz).
  Future<List<ProblemItem>> problemsForText(String path, String content);

  // ── Dil sunucuları (.yoza/lsp.json; yalnızca kullanıcı onayıyla başlar) ──
  /// Yapılandırmadaki sunucular. Hiçbir şey çalıştırmaz; dosya yoksa boş.
  Future<List<LspConfigEntry>> lspConfigPreview();

  /// Sunucuları başlatır (öncekileri kapatır). Onaydan sonra çağrılmalı.
  Future<List<LspStartResult>> lspStart();

  Future<void> lspStop();

  /// Konumlar 1 tabanlıdır. `content` kaydedilmemiş editör metnidir. Sunucu
  /// yoksa `null`/boş döner.
  Future<String?> lspHover(String path, String content, int line, int column);
  Future<List<LspLocation>> lspDefinition(
      String path, String content, int line, int column);
  Future<List<LspCompletion>> lspCompletion(
      String path, String content, int line, int column);

  // ── File browser (legacy FilesScreen) ─────────────────────────────────
  Future<String> rootPath();
  Future<List<rust.WsItem>> listDirectory(String dir, {bool includeHidden = false});
  Future<rust.WsFile> readTextFile(String path);
  Future<rust.WsFile> writeTextFile(
    String path,
    String content, {
    String? expectedVersion,
  });
  Future<void> createEntry(String path, {required bool isDir});
  Future<void> renameEntry(String from, String to);
  Future<void> deleteEntry(String path);
  Future<String> importFile({
    required String sourcePath,
    required String destDir,
    required String fileName,
  });

  void dispose();
}

class SearchHit {
  const SearchHit({
    required this.path,
    required this.line,
    required this.column,
    required this.preview,
  });
  final String path;
  final int line;
  final int column;
  final String preview;
}

/// Prefix used by Rust bridge when expectedVersion mismatches.
const kConflictPrefix = 'conflict:';

String languageIdFor(String path) {
  final name = path.replaceAll(r'\', '/').split('/').last.toLowerCase();
  final dot = name.lastIndexOf('.');
  final ext = dot <= 0 ? '' : name.substring(dot + 1);
  switch (ext) {
    case 'dart':
      return 'dart';
    case 'rs':
      return 'rust';
    case 'yaml':
    case 'yml':
      return 'yaml';
    case 'json':
      return 'json';
    case 'md':
    case 'markdown':
      return 'markdown';
    case 'toml':
      return 'toml';
    case 'py':
      return 'python';
    case 'js':
    case 'mjs':
    case 'cjs':
      return 'javascript';
    case 'ts':
    case 'tsx':
      return 'typescript';
    case 'sh':
    case 'bash':
    case 'zsh':
      return 'bash';
    case 'html':
    case 'htm':
    case 'xml':
    case 'svg':
      return 'xml';
    case 'css':
    case 'scss':
      return 'css';
    case 'sql':
      return 'sql';
    case 'go':
      return 'go';
    default:
      return 'plaintext';
  }
}

/// External / workspace file change (watcher or poll).
enum WorkspaceChangeKind { created, modified, removed, renamed }

class WorkspaceChangeEvent {
  const WorkspaceChangeEvent({
    required this.path,
    required this.kind,
    this.oldPath,
  });
  final String path;
  final WorkspaceChangeKind kind;
  final String? oldPath;
}
