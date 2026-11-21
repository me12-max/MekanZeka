# Architecture Pass 4 — production discipline

Implements the five priority refactors without breaking offline golden determinism.

## 1. Heuristic as last resort

- `ExtractionPolicy::{Production, Offline}`
- `HybridIntentExtractor::production(model)` and `.with_policy(...)`
- **Production + no model** → `IntentError::ModelRequired` (no silent heuristic primary)
- **Production + model fail / low confidence** → heuristic fallback (still last resort)
- **Offline (default)** → previous behavior for benchmarks and CI without API keys
- `IntentPipeline::production(model, constraints)` convenience constructor

## 2. Typed constraints + optional predicates

- `ConstraintKind` (PreserveApi, PreserveExistingTests, NoDatabaseTouch, …)
- `ConstraintPredicate::{ForbidTokens, RequireScopeTokens, ForbidDestructiveOn}`
- Heuristic phrase table maps into kind + predicate
- `constraint_check::{evaluate_constraints, mandatory_constraints_satisfied}`
- Serde defaults keep old JSON payloads valid (`kind=Custom`, `predicate=None`)

## 3. Golden set scale

- Core `CASES` (12): hard 100% precision/recall/constraint asserts
- `EXTENDED_CASES` (~88 via `golden_extra_cases.inc.rs`): metrics + soft recall floor ≥70%
- Path to 100+ reviewed cases without blocking CI on unreviewed templates

## 4. Feedback loop

- `feedback::{ExecutionFeedback, FailureKind, RevisionProposal}`
- `propose_revision` / `apply_revision` — pure, no LLM
- Host posts failure → typed constraints / clarifying questions → next pipeline pass

## 5. Python thin client

- `python/petek_intent/` — contract-shaped stub + subprocess client skeleton
- Core stays Rust; Python integrates via JSON / future CLI, not a second NLU engine

## Suggested verification

```bash
cargo test --test intent_benchmark -- --nocapture
cargo test constraint_check
cargo test feedback
cargo test extraction::
```
