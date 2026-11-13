# AetherOS Code Editor — Product Strategy

**Scope:** In-app code editor (workbench + standalone file views)  
**Platforms:** Mobile (compact), Tablet, Desktop / Web  
**Principle:** One editor surface. Progressive capability. Zero dual implementations.

---

## 1. Product principles

| Principle | Meaning in the editor |
|-----------|------------------------|
| **Single surface** | All code editing goes through `AetherCodeEditor`. No parallel `TextField` paths for source files. |
| **Progressive capability** | Core editing is excellent on every form factor. Advanced power features appear only when the platform can support them cleanly. |
| **Touch-first defaults, keyboard-first power** | Mobile gets larger targets, simpler chrome, word-wrap on by default. Desktop gets multi-cursor, richer find, denser gutters. |
| **Performance budget** | Debounced document sync remains. No full-string rebuilds on every keystroke for UI state. Large files degrade gracefully. |
| **Explicit capabilities** | Features are gated by `EditorCapabilities` (derived from layout mode + platform). Tests and future LSP can query the same object. |
| **Corporate cleanliness** | No experimental APIs in the public surface. No platform-specific forks of the widget tree. Feature flags live in one place. |

---

## 2. Capability matrix

| Capability | Mobile (compact) | Tablet | Desktop / Wide |
|------------|------------------|--------|----------------|
| Syntax highlighting | ✓ | ✓ | ✓ |
| Line numbers | Optional (settings) | ✓ | ✓ |
| Word wrap default | On | Off | Off |
| Find | ✓ (bottom sheet style) | ✓ | ✓ |
| Replace | ✓ | ✓ | ✓ |
| Multi-cursor | ✗ | Limited | ✓ |
| Autocomplete (keyword) | ✓ | ✓ | ✓ |
| Diff gutter | ✓ | ✓ | ✓ |
| Keyboard shortcuts (Ctrl/Cmd) | Minimal | ✓ | ✓ |
| Density | comfortable | standard | standard / compact |
| Minimap | ✗ | ✗ | Future |
| LSP / diagnostics | Future (same API) | Future | Future |

---

## 3. Architecture decisions

1. **`EditorCapabilities`** — pure value object computed from `AetherLayoutMode` + `defaultTargetPlatform`. Injected into `AetherCodeEditor`. No `MediaQuery` deep inside the editing logic beyond the initial resolution.
2. **Hooks remain** — `flushHook` / `undoHook` / `redoHook` / `revealHook` stay the contract between controller and widget. This keeps headless tests and command palette working.
3. **No second editor** — `FileEditorScreen` and `ScriptEditorScreen` migrate to the same surface (or become thin routes into the workbench editor session).
4. **Find panel** — adaptive layout: compact height + larger touch targets on mobile; classic toolbar on desktop.
5. **Settings surface** — font size, tab size, word wrap, show line numbers live in workbench settings and flow into `AetherCodeEditor` as constructor params. No hard-coded magic numbers inside the widget.

---

## 4. Out of scope (this iteration)

- Language Server Protocol / real IntelliSense
- Minimap, sticky scroll, breadcrumbs
- Full column selection / box select
- Format-on-save providers
- Multi-file search/replace

These are deliberately deferred so the core remains stable and shippable.

---

## 5. Success criteria

- Opening and editing a 2k-line Dart file feels responsive on a mid-range Android device.
- Save / dirty / conflict UX is identical whether the user is on phone or desktop.
- No code path uses a plain `TextField` for source content.
- Capability matrix is unit-testable without a full widget pump.
- Design tokens (`AetherEditor`, density, typography) are the only source of visual decisions.
