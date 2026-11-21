//! FunctionalRequirement → somut task spesifikasyonları (role-template değil).
//!
//! PlanDepth'e göre görev zinciri ölçeklenir:
//! - Minimal  → hedefli düzeltme / tek değişiklik + test
//! - Feature  → orta kapsamlı özellik dilimi
//! - Comprehensive → tam şablon + risk/geri alma

use crate::compilation::strategy::PlanDepth;
use crate::compilation::task_graph::{TaskNode, TaskPriority, TaskRole, TaskVerification};
use crate::requirement::FuncArea;
use crate::requirement::{AcceptanceCriterion, FunctionalRequirement, Priority, RequirementSet};

/// Tek bir requirement'tan üretilen planlı görevler (henüz grafa eklenmemiş).
#[derive(Debug, Clone)]
pub struct TaskSpec {
    pub node: TaskNode,
    /// Aynı requirement içindeki sıra (0 = önce).
    pub seq: u32,
}

/// Geriye uyumluluk: depth verilmezse Feature varsayılır.
pub fn expand_requirement_set(req: &RequirementSet) -> Vec<TaskSpec> {
    expand_requirement_set_with_depth(req, PlanDepth::Feature)
}

pub fn expand_requirement_set_with_depth(req: &RequirementSet, depth: PlanDepth) -> Vec<TaskSpec> {
    let mut out = Vec::new();
    let global_acceptance: Vec<String> = req.acceptance.iter().map(|a| a.text.clone()).collect();

    // Analyze her zaman (kök bağlam)
    let mut analyze = TaskNode::new(TaskRole::Analyze, format!("Analyze: {}", req.summary));
    analyze.description = req.summary.clone();
    analyze.domain_tags = req.domain_tags.clone();
    analyze.priority = map_priority(req.priority);
    analyze.capabilities = vec!["workspace_read".into(), "ai_reasoning".into()];
    analyze.verification = TaskVerification {
        method: Some("review".into()),
        expected: Some("Kapsam ve riskler net".into()),
        done: false,
    };
    out.push(TaskSpec {
        node: analyze,
        seq: 0,
    });

    if req.domain_tags.iter().any(|t| t == "docs" || t == "chore") {
        out.extend(expand_docs(req, &global_acceptance));
        return with_verification_tail(out, req);
    }

    if req.domain_tags.iter().any(|t| t == "research") {
        out.extend(expand_research(req, &global_acceptance));
        return with_verification_tail(out, req);
    }

    for fr in &req.functional {
        out.extend(expand_functional(
            fr,
            &req.acceptance,
            &req.domain_tags,
            depth,
        ));
    }

    // NFR → verification / testing hints (Comprehensive veya Feature'da tut)
    if !matches!(depth, PlanDepth::Minimal) {
        for nfr in &req.non_functional {
            let mut n = TaskNode::new(TaskRole::Custom, format!("NFR: {:?}", nfr.attribute));
            n.description = nfr.description.clone();
            n.source_requirement = Some(nfr.id);
            n.capabilities = vec!["workspace_read".into()];
            n.priority = TaskPriority::Medium;
            n.verification = TaskVerification {
                method: Some("checklist".into()),
                expected: Some(nfr.description.clone()),
                done: false,
            };
            out.push(TaskSpec { node: n, seq: 50 });
        }
    }

    with_verification_tail(out, req)
}

fn expand_docs(req: &RequirementSet, acceptance: &[String]) -> Vec<TaskSpec> {
    let mut specs = Vec::new();
    let mut locate = TaskNode::new(TaskRole::Edit, "Locate target document")
        .with_capabilities(&["workspace_read"]);
    locate.description = req.summary.clone();
    locate.acceptance_criteria = acceptance.to_vec();
    locate.priority = TaskPriority::Low;
    specs.push(TaskSpec {
        node: locate,
        seq: 1,
    });

    if req.functional.is_empty() {
        let mut edit = TaskNode::new(TaskRole::Edit, format!("Edit: {}", req.summary))
            .with_capabilities(&["workspace_read", "workspace_write"]);
        edit.description = req.summary.clone();
        edit.acceptance_criteria = acceptance.to_vec();
        edit.verification = TaskVerification {
            method: Some("markdown_lint".into()),
            expected: Some("Dosya güncel ve okunabilir".into()),
            done: false,
        };
        specs.push(TaskSpec { node: edit, seq: 2 });
        return specs;
    }

    for (index, fr) in req.functional.iter().enumerate() {
        let mut edit = TaskNode::new(TaskRole::Edit, format!("Edit: {}", fr.title))
            .with_source(fr.id)
            .with_acceptance(acceptance.to_vec())
            .with_capabilities(&["workspace_read", "workspace_write"]);
        edit.description = fr.description.clone();
        edit.priority = map_priority(fr.priority);
        edit.verification = TaskVerification {
            method: Some("markdown_lint".into()),
            expected: Some("Dosya güncel ve okunabilir".into()),
            done: false,
        };
        specs.push(TaskSpec {
            node: edit,
            seq: index as u32 + 2,
        });
    }
    specs
}

fn expand_research(req: &RequirementSet, acceptance: &[String]) -> Vec<TaskSpec> {
    if req.functional.is_empty() {
        let mut n = TaskNode::new(TaskRole::Research, format!("Research: {}", req.summary))
            .with_capabilities(&["workspace_read", "ai_reasoning"]);
        n.acceptance_criteria = acceptance.to_vec();
        n.verification = TaskVerification {
            method: Some("written_notes".into()),
            expected: Some("Bulgular kaydedildi".into()),
            done: false,
        };
        return vec![TaskSpec { node: n, seq: 1 }];
    }

    req.functional
        .iter()
        .enumerate()
        .map(|(index, fr)| {
            let mut n = TaskNode::new(TaskRole::Research, format!("Research: {}", fr.title))
                .with_source(fr.id)
                .with_acceptance(acceptance.to_vec())
                .with_capabilities(&["workspace_read", "ai_reasoning"]);
            n.description = fr.description.clone();
            n.priority = map_priority(fr.priority);
            n.verification = TaskVerification {
                method: Some("written_notes".into()),
                expected: Some("Bulgular kaydedildi".into()),
                done: false,
            };
            TaskSpec {
                node: n,
                seq: index as u32 + 1,
            }
        })
        .collect()
}

fn expand_functional(
    fr: &FunctionalRequirement,
    acceptance: &[AcceptanceCriterion],
    domain_tags: &[String],
    depth: PlanDepth,
) -> Vec<TaskSpec> {
    let acc: Vec<String> = acceptance.iter().map(|a| a.text.clone()).collect();
    let pri = map_priority(fr.priority);

    match fr.area {
        FuncArea::Docs => {
            let mut n = TaskNode::new(TaskRole::Edit, fr.title.clone())
                .with_source(fr.id)
                .with_acceptance(acc)
                .with_capabilities(&["workspace_read", "workspace_write"]);
            n.description = fr.description.clone();
            n.priority = pri;
            vec![TaskSpec { node: n, seq: 1 }]
        }
        FuncArea::Auth => expand_auth(fr, &acc, pri, depth),
        FuncArea::Ui => expand_ui(fr, &acc, pri, depth),
        FuncArea::Api => expand_api(fr, &acc, pri, depth),
        FuncArea::Data => expand_data(fr, &acc, pri, depth),
        FuncArea::Other => expand_other(fr, &acc, pri, domain_tags, depth),
    }
}

fn expand_other(
    fr: &FunctionalRequirement,
    acc: &[String],
    pri: TaskPriority,
    domain_tags: &[String],
    depth: PlanDepth,
) -> Vec<TaskSpec> {
    let mut specs = Vec::new();
    let mut seq = 1u32;

    if matches!(depth, PlanDepth::Comprehensive) || domain_tags.iter().any(|t| t == "architecture")
    {
        let mut a = TaskNode::new(TaskRole::Architecture, format!("Design: {}", fr.title))
            .with_source(fr.id)
            .with_capabilities(&["workspace_read", "ai_reasoning"]);
        a.priority = pri;
        specs.push(TaskSpec { node: a, seq });
        seq += 1;
    }

    let mut impl_n = TaskNode::new(TaskRole::Implement, format!("Implement: {}", fr.title))
        .with_source(fr.id)
        .with_acceptance(acc.to_vec())
        .with_capabilities(&["workspace_read", "workspace_write"]);
    impl_n.description = fr.description.clone();
    impl_n.priority = pri;
    specs.push(TaskSpec { node: impl_n, seq });
    seq += 1;

    // Minimal'de bile basit bir test/verify adımı bırak; Feature+ için ayrı Testing
    if !matches!(depth, PlanDepth::Minimal) {
        let mut test = TaskNode::new(TaskRole::Testing, format!("Test: {}", fr.title))
            .with_source(fr.id)
            .with_capabilities(&["workspace_read", "terminal_execution"]);
        test.acceptance_criteria = acc.to_vec();
        test.priority = pri;
        specs.push(TaskSpec { node: test, seq });
    }

    specs
}

fn expand_auth(
    fr: &FunctionalRequirement,
    acc: &[String],
    pri: TaskPriority,
    depth: PlanDepth,
) -> Vec<TaskSpec> {
    // Minimal: hedefli düzeltme (bugfix / küçük değişiklik senaryosu)
    // Feature: temel auth dilimi
    // Comprehensive: tam zincir
    let steps: &[(&str, TaskRole, &[&str])] = match depth {
        PlanDepth::Minimal => &[
            (
                "Locate and fix auth issue",
                TaskRole::Implement,
                &["workspace_read", "workspace_write"],
            ),
            (
                "Add or update auth regression test",
                TaskRole::Testing,
                &["terminal_execution", "workspace_read"],
            ),
        ],
        PlanDepth::Feature => &[
            (
                "Analyze auth flow",
                TaskRole::Architecture,
                &["workspace_read", "ai_reasoning"],
            ),
            (
                "Implement or fix auth logic",
                TaskRole::Backend,
                &["workspace_write"],
            ),
            (
                "Implement or fix login UI if needed",
                TaskRole::UiAuth,
                &["workspace_write"],
            ),
            (
                "Add auth tests",
                TaskRole::Testing,
                &["terminal_execution", "workspace_read"],
            ),
            (
                "Verify auth flow",
                TaskRole::Verification,
                &["workspace_read"],
            ),
        ],
        PlanDepth::Comprehensive => &[
            (
                "Analyze auth architecture",
                TaskRole::Architecture,
                &["workspace_read", "ai_reasoning"],
            ),
            (
                "Implement user model",
                TaskRole::Database,
                &["workspace_write"],
            ),
            (
                "Implement password hashing",
                TaskRole::Backend,
                &["workspace_write"],
            ),
            (
                "Implement login endpoint",
                TaskRole::Api,
                &["workspace_write"],
            ),
            (
                "Implement session/token handling",
                TaskRole::Backend,
                &["workspace_write"],
            ),
            ("Implement login UI", TaskRole::UiAuth, &["workspace_write"]),
            (
                "Implement logout",
                TaskRole::Implement,
                &["workspace_write"],
            ),
            (
                "Add auth tests",
                TaskRole::Testing,
                &["terminal_execution", "workspace_read"],
            ),
            (
                "Verify auth flow",
                TaskRole::Verification,
                &["workspace_read"],
            ),
        ],
    };

    steps
        .iter()
        .enumerate()
        .map(|(i, (title, role, caps))| {
            let mut n = TaskNode::new(*role, *title)
                .with_source(fr.id)
                .with_acceptance(acc.to_vec())
                .with_capabilities(caps);
            n.description = fr.description.clone();
            n.priority = pri;
            n.verification = TaskVerification {
                method: Some(
                    if matches!(role, TaskRole::Testing | TaskRole::Verification) {
                        "test".into()
                    } else {
                        "code_review".into()
                    },
                ),
                expected: Some(title.to_string()),
                done: false,
            };
            TaskSpec {
                node: n,
                seq: (i as u32) + 1,
            }
        })
        .collect()
}

fn expand_ui(
    fr: &FunctionalRequirement,
    acc: &[String],
    pri: TaskPriority,
    depth: PlanDepth,
) -> Vec<TaskSpec> {
    let titles: &[(&str, TaskRole)] = match depth {
        PlanDepth::Minimal => &[
            ("Fix or update UI for", TaskRole::Frontend),
            ("Verify UI for", TaskRole::Verification),
        ],
        PlanDepth::Feature => &[
            ("Design UI for", TaskRole::Frontend),
            ("Implement UI for", TaskRole::Frontend),
            ("Verify UI for", TaskRole::Verification),
        ],
        PlanDepth::Comprehensive => &[
            ("Design UI for", TaskRole::Frontend),
            ("Implement UI for", TaskRole::Frontend),
            ("Add UI tests for", TaskRole::Testing),
            ("Verify UI for", TaskRole::Verification),
        ],
    };
    titles
        .iter()
        .enumerate()
        .map(|(i, (prefix, role))| {
            let mut n = TaskNode::new(*role, format!("{prefix} {}", fr.title))
                .with_source(fr.id)
                .with_acceptance(acc.to_vec())
                .with_capabilities(if matches!(role, TaskRole::Frontend | TaskRole::Testing) {
                    &["workspace_read", "workspace_write"]
                } else {
                    &["workspace_read"]
                });
            n.priority = pri;
            TaskSpec {
                node: n,
                seq: (i as u32) + 1,
            }
        })
        .collect()
}

fn expand_api(
    fr: &FunctionalRequirement,
    acc: &[String],
    pri: TaskPriority,
    depth: PlanDepth,
) -> Vec<TaskSpec> {
    let titles: &[(&str, TaskRole)] = match depth {
        PlanDepth::Minimal => &[
            ("Fix or implement endpoint for", TaskRole::Api),
            ("Test API for", TaskRole::Testing),
        ],
        PlanDepth::Feature => &[
            ("Design API for", TaskRole::Architecture),
            ("Implement endpoint for", TaskRole::Api),
            ("Test API for", TaskRole::Testing),
        ],
        PlanDepth::Comprehensive => &[
            ("Design API for", TaskRole::Architecture),
            ("Implement endpoint for", TaskRole::Api),
            ("Add integration tests for", TaskRole::Testing),
            ("Verify API contract for", TaskRole::Verification),
        ],
    };
    titles
        .iter()
        .enumerate()
        .map(|(i, (prefix, role))| {
            let mut n = TaskNode::new(*role, format!("{prefix} {}", fr.title))
                .with_source(fr.id)
                .with_acceptance(acc.to_vec())
                .with_capabilities(&["workspace_read", "workspace_write"]);
            n.priority = pri;
            TaskSpec {
                node: n,
                seq: (i as u32) + 1,
            }
        })
        .collect()
}

fn expand_data(
    fr: &FunctionalRequirement,
    acc: &[String],
    pri: TaskPriority,
    depth: PlanDepth,
) -> Vec<TaskSpec> {
    let titles: &[(&str, TaskRole)] = match depth {
        PlanDepth::Minimal => &[
            ("Fix or update data layer for", TaskRole::Backend),
            ("Test data layer for", TaskRole::Testing),
        ],
        PlanDepth::Feature => &[
            ("Model data for", TaskRole::Database),
            ("Implement persistence for", TaskRole::Backend),
            ("Test data layer for", TaskRole::Testing),
        ],
        PlanDepth::Comprehensive => &[
            ("Model data for", TaskRole::Database),
            ("Implement persistence for", TaskRole::Backend),
            ("Add migration / rollback notes for", TaskRole::Architecture),
            ("Test data layer for", TaskRole::Testing),
        ],
    };
    titles
        .iter()
        .enumerate()
        .map(|(i, (prefix, role))| {
            let mut n = TaskNode::new(*role, format!("{prefix} {}", fr.title))
                .with_source(fr.id)
                .with_acceptance(acc.to_vec())
                .with_capabilities(&["workspace_read", "workspace_write"]);
            n.priority = pri;
            TaskSpec {
                node: n,
                seq: (i as u32) + 1,
            }
        })
        .collect()
}

fn with_verification_tail(mut specs: Vec<TaskSpec>, req: &RequirementSet) -> Vec<TaskSpec> {
    if !specs.iter().any(|s| s.node.role == TaskRole::Verification) {
        let mut v = TaskNode::new(TaskRole::Verification, "Final verification")
            .with_capabilities(&["workspace_read"]);
        v.acceptance_criteria = req.acceptance.iter().map(|a| a.text.clone()).collect();
        v.verification = TaskVerification {
            method: Some("acceptance".into()),
            expected: Some("All acceptance criteria met".into()),
            done: false,
        };
        specs.push(TaskSpec { node: v, seq: 1000 });
    }
    specs
}

fn map_priority(p: Priority) -> TaskPriority {
    match p {
        Priority::Low => TaskPriority::Low,
        Priority::Medium => TaskPriority::Medium,
        Priority::High => TaskPriority::High,
        Priority::Critical => TaskPriority::Critical,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::requirement::{AcceptanceCriterion, FunctionalRequirement, Priority};
    use uuid::Uuid;

    fn sample_auth_req() -> FunctionalRequirement {
        FunctionalRequirement {
            id: Uuid::new_v4(),
            title: "Login fix".into(),
            description: "Login sırasında çökme".into(),
            area: FuncArea::Auth,
            priority: Priority::High,
        }
    }

    #[test]
    fn auth_minimal_produces_short_chain() {
        let fr = sample_auth_req();
        let acc = vec!["regresyon testi geçer".into()];
        let specs = expand_auth(&fr, &acc, TaskPriority::High, PlanDepth::Minimal);
        assert!(
            specs.len() <= 3,
            "Minimal auth should be short, got {}",
            specs.len()
        );
        assert!(
            specs
                .iter()
                .any(|s| matches!(s.node.role, TaskRole::Implement)
                    || s.node.title.to_lowercase().contains("fix")),
            "expected a fix/implement step"
        );
        assert!(
            specs.iter().any(|s| s.node.role == TaskRole::Testing),
            "expected a test step"
        );
    }

    #[test]
    fn auth_comprehensive_is_longer_than_minimal() {
        let fr = sample_auth_req();
        let acc = vec!["ok".into()];
        let minimal = expand_auth(&fr, &acc, TaskPriority::High, PlanDepth::Minimal);
        let comprehensive = expand_auth(&fr, &acc, TaskPriority::High, PlanDepth::Comprehensive);
        assert!(
            comprehensive.len() > minimal.len(),
            "Comprehensive ({}) should exceed Minimal ({})",
            comprehensive.len(),
            minimal.len()
        );
    }

    #[test]
    fn expand_with_depth_docs_stays_small() {
        let req = RequirementSet {
            id: Uuid::new_v4(),
            source_intent_id: Uuid::new_v4(),
            summary: "README düzelt".into(),
            priority: Priority::Low,
            scope: crate::requirement::Scope::default(),
            functional: vec![],
            non_functional: vec![],
            constraints: vec![],
            tech_choices: vec![],
            preferences: crate::requirement::Preferences::default(),
            unknowns: crate::requirement::Unknowns::default(),
            entities: vec![],
            acceptance: vec![AcceptanceCriterion::new("yazım hatası yok")],
            domain_tags: vec!["docs".into()],
        };
        let specs = expand_requirement_set_with_depth(&req, PlanDepth::Minimal);
        assert!(
            specs.len() <= 4,
            "docs plan should stay small, got {}",
            specs.len()
        );
    }
}
