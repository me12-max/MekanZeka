/// Editörde imleç/seçim üzerinde çalışan, arayüzden bağımsız eylemler.
///
/// Mobil klavye aksesuar çubuğu ve (ileride) komut paleti bunları
/// [EditorController.runAction] ile çalıştırır; gerçek uygulama editör
/// widget'ındadır (bkz. `AetherCodeEditor`).
enum EditorAction {
  indent,
  outdent,
  selectAll,
  moveLeft,
  moveRight,
  moveUp,
  moveDown,
  lineStart,
  lineEnd,
  undo,
  redo,
  find,

  /// Odağı bırakır → yazılım klavyesi kapanır.
  hideKeyboard,
}
