import '../editor/editor_actions.dart';

/// Mobil klavye aksesuar çubuğundaki "yapışkan" Ctrl / Alt tuşları.
enum MobileModifier { ctrl, alt, fn }

/// Yazılım klavyesi gerçek Ctrl/Alt tuş olayı göndermez (metin gönderir). Bu
/// yüzden Ctrl/Alt'a basınca sonraki harfi yakalamak yerine, o değiştiriciyle
/// çalışan eylemlerin kısa bir tablosu gösterilir; dokunulan eylem çalışır.
///
/// Her satır ya bir [EditorAction] (imleç/seçim) ya da kayıtlı bir komut
/// ([commandId]) çalıştırır; böylece komut paleti ve tuş atamalarıyla aynı
/// altyapıyı kullanır.
class MobileChord {
  const MobileChord(this.key, this.label, {this.action, this.commandId})
      : assert(
          (action == null) != (commandId == null),
          'Tam olarak biri verilmeli: action veya commandId',
        );

  /// Düğmede görünen tuş, örn. "S".
  final String key;

  /// Kısa açıklama, örn. "Kaydet".
  final String label;

  final EditorAction? action;
  final String? commandId;
}

abstract final class MobileChords {
  static const ctrl = <MobileChord>[
    MobileChord('S', 'Kaydet', commandId: 'editor.save'),
    MobileChord('Z', 'Geri al', action: EditorAction.undo),
    MobileChord('Y', 'Yinele', action: EditorAction.redo),
    MobileChord('A', 'Tümünü seç', action: EditorAction.selectAll),
    MobileChord('F', 'Bul', action: EditorAction.find),
    MobileChord('P', 'Dosya aç', commandId: 'workbench.quickOpen'),
    MobileChord('⇧P', 'Komutlar', commandId: 'workbench.commandPalette'),
    MobileChord('B', 'Kenar çubuğu', commandId: 'workbench.toggleSidebar'),
    MobileChord('W', 'Sekmeyi kapat', commandId: 'editor.closeTab'),
  ];

  static const alt = <MobileChord>[
    MobileChord('Z', 'Satır kaydır', commandId: 'editor.toggleWordWrap'),
  ];

  /// Fonksiyon tuşları ve dil sunucusu eylemleri.
  static const fn = <MobileChord>[
    MobileChord('F8', 'Sonraki sorun', commandId: 'editor.nextProblem'),
    MobileChord('⇧F8', 'Önceki sorun', commandId: 'editor.prevProblem'),
    MobileChord('F12', 'Tanıma git', commandId: 'editor.goToDefinition'),
    MobileChord('⌃⌥I', 'Sembol bilgisi', commandId: 'editor.showHover'),
  ];

  static List<MobileChord> of(MobileModifier m) => switch (m) {
        MobileModifier.ctrl => ctrl,
        MobileModifier.alt => alt,
        MobileModifier.fn => fn,
      };
}
