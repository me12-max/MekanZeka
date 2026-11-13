use crate::compilation::task_graph::{TaskGraph, TaskRole};
use crate::constraints::Constraints;
use crate::errors::{IntentError, Result};
use crate::intent::{EvidenceOrigin, RiskLevel, UserIntent};
use crate::requirement::RequirementSet;

#[derive(Debug, Clone, Default)]
pub struct ValidationReport {
    pub ok: bool,
    pub warnings: Vec<String>,
    pub errors: Vec<String>,
}

pub fn validate_requirement_set(req: &RequirementSet) -> ValidationReport {
    validate_requirement_set_for_risk(req, RiskLevel::Low)
}

/// Yüksek riskli intent'lerde kanıt kökenini uyarı olarak raporlar.
/// Sentetik kanıt risk seviyesini düşürmez; yalnızca şeffaflık sağlar.
pub fn note_evidence_reliability(intent: &UserIntent, report: &mut ValidationReport) {
    let real = intent
        .analysis
        .evidence
        .iter()
        .filter(|e| !matches!(e.origin, EvidenceOrigin::SyntheticFallback))
        .count();
    let synthetic = intent
        .analysis
        .evidence
        .iter()
        .filter(|e| matches!(e.origin, EvidenceOrigin::SyntheticFallback))
        .count();
    if synthetic > 0 && real == 0 {
        report
            .warnings
            .push("all intent evidence is synthetic fallback; treat claims as ungrounded".into());
    } else if synthetic > 0 {
        report.warnings.push(format!(
            "{synthetic} synthetic evidence record(s) present alongside {real} grounded record(s)"
        ));
    }
}

pub fn validate_requirement_set_for_risk(
    req: &RequirementSet,
    risk: RiskLevel,
) -> ValidationReport {
    let mut r = ValidationReport {
        ok: true,
        ..Default::default()
    };
    if req.summary.trim().is_empty() {
        r.ok = false;
        r.errors.push("summary empty".into());
    }
    if req.functional.is_empty() {
        r.ok = false;
        r.errors.push("no functional requirements".into());
    }
    if req.acceptance.is_empty() {
        if matches!(risk, RiskLevel::High | RiskLevel::Critical) {
            r.ok = false;
            r.errors
                .push("acceptance criteria required for high-risk intent".into());
        } else {
            r.warnings.push("no acceptance criteria".into());
        }
    }
    for criterion in &req.acceptance {
        if criterion.text.trim().is_empty() {
            r.ok = false;
            r.errors.push("empty acceptance criterion".into());
            continue;
        }
        // Critical risk: doğrulama yöntemi zorunlu; kısa metin tek başına yeterli değil.
        if matches!(risk, RiskLevel::Critical) {
            if criterion.verification.is_none() {
                r.ok = false;
                r.errors.push(format!(
                    "critical-risk acceptance criterion lacks verification method: '{}'",
                    criterion.text
                ));
            }
            if criterion.text.trim().chars().count() < 12 {
                r.warnings.push(format!(
                    "critical-risk acceptance criterion may be too vague: '{}'",
                    criterion.text
                ));
            }
        }
    }
    if !req.unknowns.items.is_empty() {
        r.warnings
            .push(format!("{} unknowns", req.unknowns.items.len()));
    }
    r
}

/// Gereksinim kümesindeki alan etiketlerini `Constraints`'e karşı denetler.
pub fn validate_domains(req: &RequirementSet, constraints: &Constraints) -> Result<()> {
    for tag in &req.domain_tags {
        if !constraints.allows_domain(tag) {
            return Err(IntentError::Constraint(format!(
                "domain `{tag}` not allowed"
            )));
        }
    }
    Ok(())
}

pub fn validate_graph(graph: &TaskGraph, constraints: &Constraints) -> Result<ValidationReport> {
    let mut r = ValidationReport {
        ok: true,
        ..Default::default()
    };
    if graph.nodes.is_empty() {
        return Err(IntentError::Validation("empty task graph".into()));
    }
    graph.detect_cycle()?;

    // Kısıtlar (önceden hiçbiri uygulanmıyordu).
    let depth = graph.hierarchy_depth();
    if depth > constraints.max_depth {
        return Err(IntentError::Constraint(format!(
            "graph depth {depth} exceeds max_depth {}",
            constraints.max_depth
        )));
    }
    let width = graph.max_parallel_width()?;
    if width > constraints.max_parallel_branches {
        return Err(IntentError::Constraint(format!(
            "parallel width {width} exceeds max_parallel_branches {}",
            constraints.max_parallel_branches
        )));
    }
    for n in graph.nodes.values() {
        for tag in &n.domain_tags {
            if !constraints.allows_domain(tag) {
                return Err(IntentError::Constraint(format!(
                    "domain `{tag}` not allowed (task `{}`)",
                    n.title
                )));
            }
        }
    }

    let has_testing = graph.nodes.values().any(|n| n.role == TaskRole::Testing);
    let has_ver = graph
        .nodes
        .values()
        .any(|n| n.role == TaskRole::Verification);
    let is_docs = graph.nodes.values().any(|n| n.role == TaskRole::Edit);

    if constraints.require_testing && !has_testing && !is_docs {
        r.warnings.push("no testing node".into());
    }
    if constraints.require_verification && !has_ver {
        r.ok = false;
        r.errors.push("verification node required".into());
    }
    if !r.ok {
        return Err(IntentError::Validation(r.errors.join("; ")));
    }
    Ok(r)
}
