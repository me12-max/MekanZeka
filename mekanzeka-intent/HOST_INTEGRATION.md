# Host Integration Guide — petek-intent / mekanzeka_intent v0.4

This crate turns natural-language requests into a **versioned, non-executing plan**.
The host owns authorization, tool availability, sandbox policy, and user confirmation.

Contract version: `INTENT_PLAN_CONTRACT_VERSION = 1`.

---

## 1. Recommended call path

```text
user text + optional ProjectContextSnapshot
        │
        ▼
IntentPipeline::process / process_with_context
        │
        ├─ Ok(PipelineResult)
        │       │
        │       ▼
        │  IntentPlanContract::from_pipeline_result(objective, &result, max_parallelism)
        │       │
        │       ▼
        │  host UI / planner / runtime (re-check permissions)
        │
        └─ Err(IntentError::…)  →  map with the matrix below
```

Convenience wrappers:

- `compile_intent(input, constraints)`
- `compile_intent_with_context(input, constraints, &ctx)`

Prefer the pipeline + contract path in production so you receive ambiguity,
traceability, and quality warnings in one place.

---

## 2. Error → host action matrix

| `IntentError` | Meaning | Host should |
|---|---|---|
| `EmptyInput` | Blank request | Prompt user to type something |
| `Extraction(msg)` | Primary extractor failed (fallback may already have run internally) | Show soft error; allow retry |
| `Ambiguous(msg)` | Intent is unclear | Present clarifying questions if available; do **not** auto-execute |
| `NeedsContext { reasons, questions }` | High risk or insufficient project context | Collect context (open files, paths, domain) before re-running |
| `NeedsApproval { summary, scope, risk }` | Critical risk; explicit user approval required | Modal / confirmation with `scope` and `risk`; approval does **not** grant tool rights |
| `RequirementExtraction` / `InvalidRequirement` | Requirement layer failed | Treat as hard failure; log and surface |
| `Constraint` | Hard constraint violated | Block plan; show constraint text |
| `Compile` / `TaskGraph` / `DependencyCycle` | Graph construction failure | Hard failure; do not partial-run |
| `Validation` | Gate failed (e.g. critical goals uncovered, acceptance unlinked) | Show validation message; do not proceed |
| `UnknownNode` | Internal graph inconsistency | Hard failure |

**Important:** `NeedsApproval` is not tool authorization. After the user confirms,
the host must still enforce its own permission model before any side effect.

Ambiguity report fields on success path:

- `ambiguity.level`: `None` | `Low` | `Medium` | `High`
- `ambiguity.recommended_action`: `Proceed` | `GatherContext` | `AskClarifyingQuestion` | `RequireApproval`
- helpers: `needs_approval()`, `needs_context()`

Even on `Ok`, if `recommended_action != Proceed`, prefer following that action.

---

## 3. `IntentPlanContract` fields (stable surface)

| Field | Role |
|---|---|
| `contract_version` | Must equal `INTENT_PLAN_CONTRACT_VERSION` (1) |
| `objective` | Original user request (host applies data policy) |
| `intent` | Kind, confidence, language, tags, risk |
| `ambiguity` | Decision + questions + approval/context flags |
| `requirements` | IDs, constraints, acceptance criteria, unknowns |
| `tasks` | Topologically ordered `CompiledTask` list |
| `dependencies` | Typed edges (`FinishToStart` / `Soft` / `ParentChild`) |
| `traceability` | Goal / constraint / acceptance linkage to tasks |
| `quality` | Coverage counts and unsupported assumptions |
| `warnings` | Non-fatal issues (including uncovered goals) |
| `execution_schedule` | **Proposal only** — not a dispatch ticket |

Validation on ingest:

```rust
contract.validate()?; // rejects wrong version / empty objective / empty task set when expected
```

Hosts should ignore unknown future fields (serde default) and refuse unknown
`contract_version` values.

---

## 4. Traceability expectations

- **Goals:** every declared goal has a `GoalTraceability` entry.
  Statuses: `Covered` | `RequirementNotMatched` | `MatchedRequirementHasNoTask` | `InsufficientSignal`.
- **High / Critical goals** left in `goals_missing` cause pipeline `Validation` error.
- **Constraints:** captured in requirements ≠ preserved by tasks. Use
  `constraint_traceability[].preserved_by_task`.
- **Acceptance:** prefer `LinkedWithVerificationMethod`. Critical risk without a
  `VerificationMethod` fails validation.

Lexical matching (goal ↔ requirement) uses `normalize_for_matching` + light
Turkish morphology fold (`fold_term_for_matching`) **only inside term sets**.
Exact goal equality and deduplication stay morphology-free so distinct actions
are not collapsed.

---

## 5. Configuration

| Concern | How |
|---|---|
| Model LLM | Implement `StructuredLlm`; inject via `ModelIntentExtractor` / `HybridIntentExtractor::with_model` |
| Live model | Host implements `StructuredLlm` over its own provider layer. This crate ships **no** HTTP client (the former `EvrenLlm`/reqwest adapter was removed in the MekanZeka integration; keep it in a host-side module if needed) |
| Heuristic-only | `IntentPipeline::default()` — no network |
| Fallback policy | Only `Extraction` / `EmptyInput` fall back to heuristic; other errors propagate |
| Observability | `PipelineResult.extractor_source` (`Primary` \| `HeuristicFallback`); hybrid `ModelAttempt` |
| Constraints | `Constraints` object passed into `IntentPipeline::new` |
| Plan depth | Selected internally from risk + requirement shape (`Minimal` / `Feature` / `Comprehensive`) |

---

## 6. Security boundaries (non-negotiable)

1. This crate **never** executes tasks or calls tools.
2. Model evidence is always tagged `ModelInferred`; hosts must not treat it as user attestation.
3. Synthetic fallback evidence must not be shown as user proof.
4. `NeedsApproval` confirmation ≠ tool grant.
5. Re-validate permissions, sandbox, and rate limits on the host before any side effect.
6. Do not embed API keys in source; do not log full secrets from model responses.

---

## 7. Minimal host sketch

```rust
match IntentPipeline::default().process_with_context(user_text, &ctx) {
    Ok(result) => {
        if result.ambiguity.needs_approval() {
            // show approval UI using result.ambiguity + intent.risk_level
            return;
        }
        if result.ambiguity.needs_context() {
            // gather files / domain hints, retry
            return;
        }
        let contract = IntentPlanContract::from_pipeline_result(
            user_text,
            &result,
            max_parallelism,
        )?;
        contract.validate()?;
        // hand `contract` to planner; planner re-checks auth per task
    }
    Err(IntentError::Ambiguous(msg)) => { /* ask clarifying questions */ }
    Err(IntentError::NeedsContext { questions, .. }) => { /* collect context */ }
    Err(IntentError::NeedsApproval { summary, scope, risk }) => { /* modal */ }
    Err(other) => { /* hard failure UI + log */ }
}
```

---

## 8. Verification checklist before treating a build as RC

```sh
cargo fmt --check
cargo test
cargo clippy --all-targets --all-features -- -D warnings
# optional live model path (requires EVREN_API_KEY):
cargo run --example hybrid_intent_test
```

Golden quality regressions live in `tests/intent_quality_regression.rs`
(TR/EN distinct actions, contextual dedup, vague/high-risk gates, traceability).
