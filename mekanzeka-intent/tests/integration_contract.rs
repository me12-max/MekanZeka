use mekanzeka_intent::{IntentPipeline, IntentPlanContract, INTENT_PLAN_CONTRACT_VERSION};

fn contract() -> IntentPlanContract {
    let objective = "README dosyasını düzelt";
    let result = IntentPipeline::default()
        .process(objective)
        .expect("pipeline should produce a plan");
    IntentPlanContract::from_pipeline_result(objective, &result, 2)
        .expect("valid pipeline result should export as a contract")
}

#[test]
fn contract_has_versioned_objective_tasks_and_schedule() {
    let contract = contract();
    assert_eq!(contract.contract_version, INTENT_PLAN_CONTRACT_VERSION);
    assert_eq!(contract.objective, "README dosyasını düzelt");
    assert!(!contract.tasks.is_empty());
    assert_eq!(contract.execution_schedule.max_parallelism, 2);
    contract
        .validate()
        .expect("contract references should be valid");
}

#[test]
fn contract_round_trips_through_json() {
    let contract = contract();
    let json = contract.to_json().expect("contract should serialize");
    let restored = IntentPlanContract::from_json(&json).expect("contract should deserialize");
    assert_eq!(restored.contract_version, contract.contract_version);
    assert_eq!(restored.objective, contract.objective);
    assert_eq!(restored.tasks.len(), contract.tasks.len());
    assert_eq!(restored.dependencies.len(), contract.dependencies.len());
}

#[test]
fn contract_rejects_empty_objective() {
    let result = IntentPipeline::default()
        .process("README dosyasını düzelt")
        .unwrap();
    assert!(IntentPlanContract::from_pipeline_result("  ", &result, 2).is_err());
}

#[test]
fn contract_rejects_zero_parallelism() {
    let result = IntentPipeline::default()
        .process("README dosyasını düzelt")
        .unwrap();
    assert!(
        IntentPlanContract::from_pipeline_result("README dosyasını düzelt", &result, 0).is_err()
    );
}

#[test]
fn contract_preserves_ambiguity_and_traceability() {
    let contract = contract();
    assert!((0.0..=1.0).contains(&contract.intent.confidence));
    assert!(!contract.traceability.acceptance_criteria.is_empty());
    assert!(contract
        .traceability
        .acceptance_criteria
        .iter()
        .all(|criterion| {
            criterion
                .task_ids
                .iter()
                .all(|task_id| contract.tasks.iter().any(|task| task.id == *task_id))
        }));
}

#[test]
fn contract_validation_rejects_unknown_task_dependency() {
    let mut contract = contract();
    contract.tasks[0].depends_on.push(uuid::Uuid::new_v4());
    assert!(contract.validate().is_err());
}

#[test]
fn contract_exports_dependency_edge_semantics() {
    let contract = contract();
    assert!(contract.dependencies.iter().all(|edge| {
        contract.tasks.iter().any(|task| task.id == edge.from)
            && contract.tasks.iter().any(|task| task.id == edge.to)
    }));
}
