# petek-intent — standalone module

This package contains only the `petek-intent` Rust crate. Runtime/planner integration files are intentionally excluded; integration is a later phase.

## Crate identity
- Cargo package: `petek-intent`
- Rust library crate: `mekanzeka_intent`
- Edition: 2024

## Verify locally
From this directory, run:

```sh
cargo fmt --check
cargo test
cargo clippy --all-targets --all-features -- -D warnings
```

## Current module boundary
`UserIntent → ambiguity analysis → RequirementSet → validation → TaskGraph → consistency report → IntentPlanContract`

## Host integration
See **[HOST_INTEGRATION.md](HOST_INTEGRATION.md)** for the error→action matrix, contract field guarantees, security boundaries, and a minimal host sketch.

## This quality pass
- Added Turkish-aware matching normalization and applied it to intent and requirement extraction.
- Preserved structured intent analysis from model responses: secondary intents, goals, constraints, outcomes, risk, evidence, and unknowns.
- Merged heuristic signals into sufficiently confident model results when model fields are absent, rather than silently discarding constraints/risk hints.
- Improved heuristic secondary-intent, expected-outcome, and destructive-operation risk signals.
- Made ambiguity context resolution depend on a focused target rather than any arbitrary file in the workspace.
- Added regression tests for Turkish matching, model analysis parsing, hybrid merging, focused context, and critical approval.
- Fixed a Unicode-safe sentence truncation edge case and synchronized the lockfile's root package name with Cargo.toml.
- Added conservative phrase-level contradiction checks for explicit architecture-preservation/change and data-deletion conflicts; conflicting instructions now request clarification, while a lone preservation constraint remains non-blocking.
- Strengthened regression coverage for Turkish vague requests, goal/task traceability, and high-risk acceptance/risk-review traceability.
- **Adaptive task compilation (PlanDepth)**: `expand_requirement_set_with_depth` now scales Auth / UI / API / Data / Other task chains by Minimal / Feature / Comprehensive. Simple bug-fixes no longer expand into full multi-step scaffolds. Risk-aware depth selection + consistency gates remain in the pipeline.
- Tightened acceptance-criteria checks for Critical-risk intents.
- **Heuristic extractor v2**: richer goals, constraints (architecture / API / tests / minimal-change), domain tags (auth, frontend, api, database, …), nuanced risk, expected outcomes, unknowns for vague requests, improved Turkish coverage and secondary-intent signals.
- **P0 gates**: `NeedsApproval` (critical risk, structured scope) and `NeedsContext` (high risk without sufficient project context) are distinct from `Ambiguous`. GatherContext no longer silently proceeds.
- **Goal coverage gate**: High/Critical goals in `goals_missing` now fail the pipeline.
- **Fallback discipline**: only `Extraction` / `EmptyInput` fall back to heuristic; other errors propagate. `ExtractorSource` reports which path ran.
- **Acceptance verification**: `VerificationMethod` (Test / StaticCheck / Measurement / HumanReview); critical risk without a method fails validation.
- **Lexical matching (quality pass)**: `fold_term_for_matching` applies a single conservative Turkish case/plural strip inside term-set coverage only; exact goal equality and dedup remain morphology-free so distinct actions are not collapsed. Expanded bilingual stop-word list.
- **Golden regressions expanded**: TR + EN triple-action preservation, mixed-language goals, vague-request and high-risk gates, goal→task traceability shape, normalization edge cases (`tests/intent_quality_regression.rs`).
- **Host guide**: `HOST_INTEGRATION.md` locks API contract usage, error behaviour, and configuration for an independent release candidate.

## Verification status
Run the commands in **Verify locally** on a working Rust toolchain before treating this package as verified. This archive does not include runtime/planner integration. Crate-index availability may block `cargo test` in restricted environments; prefer a normal crates.io mirror.

## Integration contract (Stage 6)

`IntentPlanContract::from_pipeline_result(objective, &result, max_parallelism)` exports a versioned, validated JSON contract for a host application. It includes the objective, ambiguity decision, requirement identifiers, compiled tasks, typed dependency edges, traceability, quality warnings, and a scheduling proposal. It does not execute tasks or authorize tools. See `STAGE6_NOTES.md`.


### Model destekli Intent ve güvenli fallback (Stage 7)

`ModelIntentExtractor`, `StructuredLlm` üzerinden yapılandırılmış model çıktısı alır. Canlı model bağlantısı host'un sorumluluğundadır: bu crate (MekanZeka entegrasyonunda) HTTP istemcisi içermez; `EvrenLlm`/`examples/*` bağımsız pakette kalmıştır. Model kullanımı isteğe bağlıdır.

Model cevabı kabul edilmeden önce intent türü ve güven skoru doğrulanır. Kanıt kaynakları yalnızca kullanıcı girdisi veya sağlanan proje bağlamı içinde bulunuyorsa tutulur; kanıtın kökenini model belirleyemez ve kabul edilen model kanıtları `ModelInferred` olarak işaretlenir.

`HybridIntentExtractor::extract_with_trace` sonuçla birlikte model denemesini de verir: `NotConfigured`, `Used`, `LowConfidence` veya `Failed`. Böylece modelin kullanılmaması, düşük güven ve bağlantı/çıktı hatası ayrı ayrı gözlemlenebilir. Model hatası veya düşük güven durumunda sezgisel çıkarım devreye girer.

Canlı bağlantı örnekleri yalnızca bağımsız `petek-intent` paketindedir (`cargo run --example hybrid_intent_test`); host kopyasında yoktur. Otomatik testler ağ veya API anahtarı gerektirmez.
