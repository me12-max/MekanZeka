# AetherOS Editor Patch — Mobil + Desktop

Bu paket, kod editörünün **tek yüzey** migrasyonunu içerir.

## Uygulama

Proje kökünde (`flutter_app/`) dosyaları aynı göreli yollara kopyalayın:

```bash
# Örnek
cp -R aetheros_editor_patch/lib/*   path/to/flutter_app/lib/
cp -R aetheros_editor_patch/test/*  path/to/flutter_app/test/
cp -R aetheros_editor_patch/docs/*  path/to/flutter_app/docs/
```

**Yeni dosya:** `lib/editor/editor_capabilities.dart`  
Diğerleri mevcut dosyaların üzerine yazılır.

## Değişen dosyalar

| Dosya | Ne yaptı |
|-------|----------|
| `lib/editor/editor_capabilities.dart` | **Yeni** — platform/layout capability matrisi |
| `lib/ui/widgets/aether_code_editor.dart` | Capability entegrasyonu, mobil IME güvenliği |
| `lib/ui/widgets/aether_code_editor_find.dart` | Dokunmatik hedef boyutları |
| `lib/ui/shell/editor_area.dart` | Preferences → editor |
| `lib/state/editor_state.dart` | `EditorPreferences` + persist |
| `lib/features/.../file_editor_screen.dart` | TextField → AetherCodeEditor |
| `lib/features/.../script_editor_screen.dart` | TextField → AetherCodeEditor |
| `lib/ui/views/settings/settings_view.dart` | Editör toggle’ları |
| `lib/commands/built_in_commands.dart` | toggleWordWrap / toggleLineNumbers / reset |
| `lib/commands/keybinding.dart` | Alt+Z |
| `test/editor/editor_capabilities_test.dart` | Unit test |
| `test/state/editor_preferences_test.dart` | Unit test |

## Test

```bash
cd path/to/flutter_app
flutter pub get
flutter test test/editor test/state
flutter run   # cihaz veya emülatör
```

### Manuel kontrol listesi

**Mobil (compact / telefon)**
- [ ] Word wrap varsayılan açık
- [ ] Satır numarası varsayılan kapalı (veya ayardan açılabiliyor)
- [ ] Soft keyboard ile yazı sorunsuz (IME bozulmuyor)
- [ ] Find paneli ikonları dokunulabilir (≥48px)
- [ ] Multi-cursor yok (Alt+↑/↓ etkisiz)

**Desktop**
- [ ] Word wrap varsayılan kapalı
- [ ] Satır numarası varsayılan açık
- [ ] Ctrl/Cmd+S, Z, F çalışıyor
- [ ] Alt+↑/↓ multi-cursor
- [ ] Alt+Z word wrap toggle
- [ ] Command palette: “Toggle Word Wrap”, “Toggle Line Numbers”

**Ortak**
- [ ] Workbench’te dosya aç → AetherCodeEditor
- [ ] FileEditorScreen (standalone) aynı yüzey
- [ ] ScriptEditorScreen WAT/JSON aynı yüzey
- [ ] Ayarlar → Editör → toggle + “Platform varsayılanlarına dön”
- [ ] Kaydet / dirty / conflict akışı bozulmadı

## Notlar

- `null` preference = platform capability varsayılanı.
- LSP / minimap / format-on-save bu paketin dışında.
