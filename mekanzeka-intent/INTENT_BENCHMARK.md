# Intent Quality Benchmark — Quality Pass 3

This deterministic benchmark measures three separate dimensions of the heuristic extractor:

- **Action precision:** the share of extracted goal entries that map one-to-one to expected actions.
- **Action recall:** the share of expected actions represented in extracted goals.
- **Constraint preservation:** the share of explicitly expected constraints found in `IntentAnalysis.constraints`.

The initial golden dataset includes 12 Turkish, English, and mixed-language cases covering action conjunctions, three-action requests, comma-separated actions, non-action conjunctions, and explicit API/test/database constraints.

Run from the crate root:

```bash
cargo test --test intent_benchmark -- --nocapture
cargo test
cargo clippy --all-targets --all-features -- -D warnings
```

The benchmark deliberately fails on missing actions, unexpected goal entries, or missing expected constraints. Expand the dataset with reviewed examples when a regression is found. Avoid interpreting this small golden set as a statistically representative estimate of general language understanding.

## Interpretation

A 100% score means only that the current implementation matches this dataset's expected labels. It does not prove general precision, recall, or safety. Keep the cases stable between releases and review new cases before adding them.
