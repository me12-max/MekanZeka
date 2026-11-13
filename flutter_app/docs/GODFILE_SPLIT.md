# Godfile split

## Dart constraint

A **class body cannot be split across `part` files**. Only additional
library-level types (widgets, models, helpers) belong in parts.

`AetherApplication` and `FrbAgentService` therefore stay in single files
(private fields require same-class methods).

## Application layer

| File | Notes |
|------|--------|
| `application.dart` | Full composition root (single class) |
| `application_lsp.dart` | **Extension** library (public helpers only) |

## UI (valid part splits — separate widgets/classes)

| File | Responsibility |
|------|----------------|
| `settings/settings_view.dart` | Page layout |
| `settings/settings_view_widgets.dart` | Cards / switches / runtime |
| `audit/audit_view.dart` | List + load |
| `audit/audit_view_integrity.dart` | Chain banner |
| `audit/audit_view_events.dart` | Event tiles |
| `audit/audit_view_anchor.dart` | Anchor dialog |
| `wasm/wasm_module_screen.dart` | Screen |
| `wasm/wasm_module_model.dart` | Model |
| `wasm/wasm_module_card.dart` | Card |
| `aether_code_editor*.dart` | Editor + indicator/find/autocomplete/models |
| `aether_workbench` + actions/shortcuts | Mixins (not class-body parts) |
