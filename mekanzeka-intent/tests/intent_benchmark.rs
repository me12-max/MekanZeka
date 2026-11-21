//! Deterministic intent-quality benchmark for the heuristic extractor.
//!
//! The dataset is intentionally small and readable. It measures action precision,
//! action recall, and preservation of explicitly stated constraints. It is not a
//! claim of general natural-language accuracy; expand it with reviewed examples.
use mekanzeka_intent::extraction::{HeuristicExtractor, IntentExtractor};
use mekanzeka_intent::{normalize_for_matching, IntentConstraint};

struct Case {
    name: &'static str,
    input: &'static str,
    expected_actions: &'static [&'static str],
    expected_constraints: &'static [&'static str],
}

const CASES: &[Case] = &[
    Case {
        name: "turkish_two_actions_ve",
        input: "API endpoint ekle ve README'yi güncelle",
        expected_actions: &["API endpoint ekle", "README'yi güncelle"],
        expected_constraints: &[],
    },
    Case {
        name: "english_two_actions_and",
        input: "Add an API endpoint and update the README",
        expected_actions: &["Add an API endpoint", "update the README"],
        expected_constraints: &[],
    },
    Case {
        name: "mixed_language_actions",
        input: "README'yi update et and fix the broken link",
        expected_actions: &["README'yi update et", "fix the broken link"],
        expected_constraints: &[],
    },
    Case {
        name: "turkish_three_actions",
        input: "Hatayı düzelt ve test ekle ve README'yi güncelle",
        expected_actions: &["Hatayı düzelt", "test ekle", "README'yi güncelle"],
        expected_constraints: &[],
    },
    Case {
        name: "comma_separated_actions",
        input: "Hatayı düzelt, test ekle",
        expected_actions: &["Hatayı düzelt", "test ekle"],
        expected_constraints: &[],
    },
    Case {
        name: "keep_and_add_are_distinct",
        input: "Mevcut testleri koru ve yeni testler ekle",
        expected_actions: &["Mevcut testleri koru", "yeni testler ekle"],
        expected_constraints: &[],
    },
    Case {
        name: "no_split_without_two_actions",
        input: "Frontend ve backend desteği ekle",
        expected_actions: &["Frontend ve backend desteği ekle"],
        expected_constraints: &[],
    },
    Case {
        name: "api_change_constraint_tr",
        input: "Login hatasını düzelt, API'yi değiştirme",
        expected_actions: &["Login hatasını düzelt"],
        expected_constraints: &["api'yi değiştirme"],
    },
    Case {
        name: "existing_tests_constraint_tr",
        input: "Performansı artır ama mevcut testleri silme",
        expected_actions: &["Performansı artır"],
        expected_constraints: &["mevcut testleri silme"],
    },
    Case {
        name: "database_constraint_tr",
        input: "Servis hatasını düzelt, veritabanına dokunma",
        expected_actions: &["Servis hatasını düzelt"],
        expected_constraints: &["veritabanına dokunma"],
    },
    Case {
        name: "api_change_constraint_en",
        input: "Fix the login bug, do not change the API",
        expected_actions: &["Fix the login bug"],
        expected_constraints: &["do not change the api"],
    },
    Case {
        name: "existing_tests_constraint_en",
        input: "Improve performance and do not delete existing tests",
        expected_actions: &["Improve performance"],
        expected_constraints: &["do not delete existing tests"],
    },
    Case {
        name: "pure_prohibition_is_not_an_action",
        input: "API'yi değiştirme",
        expected_actions: &[],
        expected_constraints: &["api'yi değiştirme"],
    },
];

/// Extended reviewed set (~90). The hard set above has exact expectations;
/// this larger set enforces conservative quality floors and rejects extraction errors.
const EXTENDED_CASES: &[Case] = include!("data/golden_extra_cases.inc");

fn norm(value: &str) -> String {
    normalize_for_matching(value)
}

fn constraint_present(constraints: &[IntentConstraint], expected: &str) -> bool {
    let expected = norm(expected);
    constraints
        .iter()
        .any(|c| norm(&c.description).contains(&expected))
}

#[test]
fn golden_benchmark_measures_action_precision_recall_and_constraints() {
    let extractor = HeuristicExtractor;
    let mut expected_actions = 0usize;
    let mut matched_actions = 0usize;
    let mut extracted_goals = 0usize;
    let mut matched_goals = 0usize;
    let mut expected_constraints = 0usize;
    let mut preserved_constraints = 0usize;
    let mut failures = Vec::new();

    for case in CASES {
        let intent = extractor.extract(case.input).expect(case.name);
        let goals: Vec<String> = intent
            .analysis
            .goals
            .iter()
            .map(|goal| norm(&goal.description))
            .collect();

        // One extracted goal can satisfy at most one expected action. This catches
        // the case where two expected actions remain collapsed into one goal.
        let mut used_goals = vec![false; goals.len()];
        let mut case_matched_actions = 0usize;
        let mut case_matched_goals = 0usize;
        for expected in case.expected_actions {
            expected_actions += 1;
            let expected = norm(expected);
            if let Some(index) = goals
                .iter()
                .enumerate()
                .position(|(index, goal)| !used_goals[index] && goal.contains(&expected))
            {
                used_goals[index] = true;
                case_matched_actions += 1;
                case_matched_goals += 1;
            } else {
                failures.push(format!(
                    "{}: missing action `{}`; goals={:?}",
                    case.name, expected, goals
                ));
            }
        }
        matched_actions += case_matched_actions;
        extracted_goals += goals.len();
        matched_goals += case_matched_goals;

        for expected in case.expected_constraints {
            expected_constraints += 1;
            if constraint_present(&intent.analysis.constraints, expected) {
                preserved_constraints += 1;
            } else {
                failures.push(format!(
                    "{}: missing constraint `{}`; actual={:?}",
                    case.name, expected, intent.analysis.constraints
                ));
            }
        }
    }

    let recall = matched_actions as f64 / expected_actions.max(1) as f64;
    let precision = matched_goals as f64 / extracted_goals.max(1) as f64;
    let constraint_preservation = preserved_constraints as f64 / expected_constraints.max(1) as f64;

    println!(
        "intent benchmark: cases={}, expected_actions={}, extracted_goals={}, \
         action_precision={:.1}%, action_recall={:.1}%, \
         constraint_preservation={:.1}%, failures={}",
        CASES.len(),
        expected_actions,
        extracted_goals,
        precision * 100.0,
        recall * 100.0,
        constraint_preservation * 100.0,
        failures.len()
    );

    assert!(
        failures.is_empty(),
        "benchmark failures:\n{}",
        failures.join("\n")
    );
    assert_eq!(
        matched_actions, expected_actions,
        "action recall must be 100%"
    );
    assert_eq!(
        matched_goals, extracted_goals,
        "unexpected goals reduce precision"
    );
    assert_eq!(preserved_constraints, expected_constraints);
}

#[test]
fn action_conjunctions_split_only_when_both_sides_are_actionable() {
    let extractor = HeuristicExtractor;
    let input = "Frontend ve backend desteği ekle";
    let intent = extractor.extract(input).unwrap();
    assert_eq!(intent.analysis.goals.len(), 1);
    assert!(norm(&intent.analysis.goals[0].description).contains("frontend ve backend"));
}

#[test]
fn extended_golden_set_reports_metrics() {
    let extractor = HeuristicExtractor;
    let mut expected_actions = 0usize;
    let mut matched_actions = 0usize;
    let mut extracted_goals = 0usize;
    let mut matched_goals = 0usize;
    let mut expected_constraints = 0usize;
    let mut preserved_constraints = 0usize;
    let mut soft_failures = Vec::new();

    for case in EXTENDED_CASES {
        // Count expectations before extraction so a failed case cannot vanish
        // from the recall/constraint denominators.
        expected_actions += case.expected_actions.len();
        expected_constraints += case.expected_constraints.len();
        let intent = match extractor.extract(case.input) {
            Ok(i) => i,
            Err(e) => {
                soft_failures.push(format!("{}: extract error {e}", case.name));
                continue;
            }
        };
        let goals: Vec<String> = intent
            .analysis
            .goals
            .iter()
            .map(|goal| norm(&goal.description))
            .collect();
        let mut used = vec![false; goals.len()];
        for expected in case.expected_actions {
            let expected = norm(expected);
            if let Some(index) = goals
                .iter()
                .enumerate()
                .position(|(i, g)| !used[i] && g.contains(&expected))
            {
                used[index] = true;
                matched_actions += 1;
                matched_goals += 1;
            } else {
                soft_failures.push(format!(
                    "{}: missing action `{}`; goals={:?}",
                    case.name, expected, goals
                ));
            }
        }
        extracted_goals += goals.len();
        for expected in case.expected_constraints {
            if constraint_present(&intent.analysis.constraints, expected) {
                preserved_constraints += 1;
            } else {
                soft_failures.push(format!("{}: missing constraint `{}`", case.name, expected));
            }
        }
    }

    let recall = matched_actions as f64 / expected_actions.max(1) as f64;
    let precision = matched_goals as f64 / extracted_goals.max(1) as f64;
    let cp = preserved_constraints as f64 / expected_constraints.max(1) as f64;
    println!(
        "extended golden: cases={}, expected_actions={}, extracted_goals={}, \
         precision={:.1}%, recall={:.1}%, constraint_preservation={:.1}%, soft_failures={}",
        EXTENDED_CASES.len(),
        expected_actions,
        extracted_goals,
        precision * 100.0,
        recall * 100.0,
        cp * 100.0,
        soft_failures.len()
    );
    // The extended set is still growing, so use reviewed-set floors rather
    // than demanding perfection; extraction errors must never be silently skipped.
    assert!(
        soft_failures.is_empty(),
        "extended benchmark failures (including extraction errors):\n{}",
        soft_failures
            .iter()
            .take(20)
            .cloned()
            .collect::<Vec<_>>()
            .join("\n")
    );
    assert!(
        recall >= 0.70,
        "extended recall {:.1}% below 70%",
        recall * 100.0
    );
    assert!(
        precision >= 0.70,
        "extended precision {:.1}% below 70%",
        precision * 100.0
    );
    assert!(
        cp >= 0.70,
        "extended constraint preservation {:.1}% below 70%",
        cp * 100.0
    );
}
