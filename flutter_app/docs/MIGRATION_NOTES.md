# Editor Migration Notes

## What changed

1. **`EditorCapabilities`** (`lib/editor/editor_capabilities.dart`)  
   Single source of truth for platform/layout-adaptive behaviour. Unit-testable.

2. **`AetherCodeEditor`**  
   - Accepts optional `capabilities` (or resolves from `layoutModeOf`).
   - Multi-cursor and rich keyboard shortcuts only when capability is on.
   - Mobile path never intercepts IME keys.
   - Line numbers / word-wrap defaults come from capabilities (overridable).
   - Find panel adapts touch targets and density.

3. **No dual editors**  
   Standalone screens (`FileEditorScreen`, `ScriptEditorScreen`) must stop using plain `TextField` for source content. Prefer routing into the workbench editor session, or embed `AetherCodeEditor` with a short-lived `EditorController`.

## Integration steps

### 1. Add the capabilities file
Copy `lib/editor/editor_capabilities.dart` into the main tree.

### 2. Replace the widget parts
Replace:
- `lib/ui/widgets/aether_code_editor.dart`
- `lib/ui/widgets/aether_code_editor_find.dart`
- `lib/ui/widgets/aether_code_editor_indicator.dart`
- `lib/ui/widgets/aether_code_editor_autocomplete.dart`

(Keep existing imports for theme / syntax tokens.)

### 3. Call site (editor area)
```dart
AetherCodeEditor(
  controller: controller,
  onSave: onSave,
  onDirtyChanged: onDirtyChanged,
  // capabilities: null → auto-resolve from layout mode
)
```

Optional explicit override for tests:
```dart
AetherCodeEditor(
  controller: controller,
  capabilities: EditorCapabilities.desktop,
)
```

### 4. Retire plain TextField editors
- Prefer opening files via the workbench (`EditorSession` + `AetherEditorArea`).
- If a full-screen route is still required (deep link / share target), wrap:

```dart
final doc = EditorDocument(path: path, content: content, languageId: lang);
final ctrl = EditorController(doc);
// ...
AetherCodeEditor(
  controller: ctrl,
  onSave: (p) async { /* write + markSaved */ },
)
```

### 5. Tests
```dart
test('mobile disables multi-cursor', () {
  final caps = EditorCapabilities.resolve(
    layoutMode: AetherLayoutMode.mobile,
    platform: TargetPlatform.android,
  );
  expect(caps.multiCursor, isFalse);
  expect(caps.wordWrapDefault, isTrue);
});
```

## Deliberately out of scope

- LSP / diagnostics
- Minimap, sticky scroll
- Format-on-save providers
- Full regex find UI (hook is ready via `richFind` flag)

These can be layered on the same capability object later without reshaping the widget.
