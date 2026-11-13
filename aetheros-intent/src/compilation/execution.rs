//! Deterministic execution scheduling for task graphs.
//!
//! This module proposes which tasks may run next. It does not execute tasks,
//! mutate task status, or bypass runtime permissions/approval checks.
use std::collections::HashMap;
use uuid::Uuid;

use serde::{Deserialize, Serialize};

use crate::compilation::dependency::DependencyKind;
use crate::compilation::task_graph::{TaskGraph, TaskPriority, TaskStatus};
use crate::errors::{IntentError, Result};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum DependencyBlockKind {
    Failed,
    Blocked,
    Skipped,
}

/// A pending task that cannot run because a hard prerequisite ended unsuccessfully.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DependencyBlock {
    pub task_id: Uuid,
    pub dependency_id: Uuid,
    pub dependency_status: TaskStatus,
    pub kind: DependencyBlockKind,
}

/// Snapshot of the next execution decisions for a graph at its current statuses.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ExecutionSchedule {
    /// Tasks selected for the next batch, respecting `max_parallelism`.
    pub ready_tasks: Vec<Uuid>,
    /// Runnable tasks deferred only because the batch capacity was reached.
    pub deferred_ready_tasks: Vec<Uuid>,
    /// Pending tasks whose hard dependencies have not all completed yet.
    pub waiting_tasks: Vec<Uuid>,
    /// Pending tasks blocked by a failed, blocked, or skipped hard dependency.
    pub blocked_tasks: Vec<DependencyBlock>,
    /// Tasks already marked `Blocked` by an external runtime or user.
    pub already_blocked_tasks: Vec<Uuid>,
    pub running_tasks: Vec<Uuid>,
    pub completed_tasks: Vec<Uuid>,
    pub failed_tasks: Vec<Uuid>,
    pub skipped_tasks: Vec<Uuid>,
    pub max_parallelism: usize,
}

impl ExecutionSchedule {
    /// True when no task is ready, deferred, waiting, or currently running.
    /// This is a scheduler-level condition, not proof that the plan succeeded.
    pub fn has_no_runnable_work(&self) -> bool {
        self.ready_tasks.is_empty()
            && self.deferred_ready_tasks.is_empty()
            && self.waiting_tasks.is_empty()
            && self.running_tasks.is_empty()
    }

    /// True only when every task in the graph has completed successfully.
    pub fn all_tasks_completed(&self, total_tasks: usize) -> bool {
        total_tasks > 0
            && self.completed_tasks.len() == total_tasks
            && self.failed_tasks.is_empty()
            && self.skipped_tasks.is_empty()
            && self.blocked_tasks.is_empty()
            && self.already_blocked_tasks.is_empty()
            && self.waiting_tasks.is_empty()
            && self.running_tasks.is_empty()
            && self.ready_tasks.is_empty()
            && self.deferred_ready_tasks.is_empty()
    }
}

/// Build a deterministic batch of tasks eligible for execution.
///
/// Only `FinishToStart` dependencies gate readiness. `Soft` and `ParentChild`
/// edges describe preferences/hierarchy and do not block execution. A missing
/// edge kind for a dependency stored on a node is treated as `FinishToStart`
/// for backwards compatibility with serialized graphs.
pub fn schedule_execution(graph: &TaskGraph, max_parallelism: usize) -> Result<ExecutionSchedule> {
    if max_parallelism == 0 {
        return Err(IntentError::TaskGraph(
            "max_parallelism must be greater than zero".into(),
        ));
    }
    graph.detect_cycle()?;

    let mut edge_kinds = HashMap::new();
    for edge in &graph.edges {
        if !graph.nodes.contains_key(&edge.from) || !graph.nodes.contains_key(&edge.to) {
            return Err(IntentError::TaskGraph(
                "dependency edge references a task missing from the graph".into(),
            ));
        }
        edge_kinds.insert((edge.from, edge.to), edge.kind);
    }

    let mut ready = Vec::new();
    let mut waiting = Vec::new();
    let mut blocked = Vec::new();
    let mut already_blocked = Vec::new();
    let mut running = Vec::new();
    let mut completed = Vec::new();
    let mut failed = Vec::new();
    let mut skipped = Vec::new();

    for node in graph.nodes.values() {
        match node.status {
            TaskStatus::Done => completed.push(node.id),
            TaskStatus::Failed => failed.push(node.id),
            TaskStatus::Skipped => skipped.push(node.id),
            TaskStatus::Blocked => already_blocked.push(node.id),
            TaskStatus::Running => running.push(node.id),
            TaskStatus::Pending | TaskStatus::Ready => {
                let mut is_waiting = false;
                let mut dependency_failure = None;
                for dependency_id in &node.dependencies {
                    let kind = edge_kinds
                        .get(&(*dependency_id, node.id))
                        .copied()
                        .unwrap_or(DependencyKind::FinishToStart);
                    if kind != DependencyKind::FinishToStart {
                        continue;
                    }
                    let dependency = graph.nodes.get(dependency_id).ok_or_else(|| {
                        IntentError::TaskGraph(format!(
                            "task {} depends on missing task {}",
                            node.id, dependency_id
                        ))
                    })?;
                    match dependency.status {
                        TaskStatus::Done => {}
                        TaskStatus::Failed => {
                            dependency_failure = Some((
                                dependency.id,
                                dependency.status,
                                DependencyBlockKind::Failed,
                            ));
                            break;
                        }
                        TaskStatus::Blocked => {
                            dependency_failure = Some((
                                dependency.id,
                                dependency.status,
                                DependencyBlockKind::Blocked,
                            ));
                            break;
                        }
                        TaskStatus::Skipped => {
                            dependency_failure = Some((
                                dependency.id,
                                dependency.status,
                                DependencyBlockKind::Skipped,
                            ));
                            break;
                        }
                        TaskStatus::Pending | TaskStatus::Ready | TaskStatus::Running => {
                            is_waiting = true;
                        }
                    }
                }
                if let Some((dependency_id, dependency_status, kind)) = dependency_failure {
                    blocked.push(DependencyBlock {
                        task_id: node.id,
                        dependency_id,
                        dependency_status,
                        kind,
                    });
                } else if is_waiting {
                    waiting.push(node.id);
                } else {
                    ready.push(node.id);
                }
            }
        }
    }

    ready.sort_by_key(|id| task_sort_key(graph, *id));
    waiting.sort_by_key(|id| task_sort_key(graph, *id));
    running.sort_by_key(|id| task_sort_key(graph, *id));
    completed.sort_by_key(|id| task_sort_key(graph, *id));
    failed.sort_by_key(|id| task_sort_key(graph, *id));
    skipped.sort_by_key(|id| task_sort_key(graph, *id));
    blocked.sort_by_key(|item| (task_sort_key(graph, item.task_id), item.dependency_id));
    already_blocked.sort_by_key(|id| task_sort_key(graph, *id));

    let split_at = ready.len().min(max_parallelism);
    let deferred_ready_tasks = ready.split_off(split_at);
    Ok(ExecutionSchedule {
        ready_tasks: ready,
        deferred_ready_tasks,
        waiting_tasks: waiting,
        blocked_tasks: blocked,
        already_blocked_tasks: already_blocked,
        running_tasks: running,
        completed_tasks: completed,
        failed_tasks: failed,
        skipped_tasks: skipped,
        max_parallelism,
    })
}

fn task_sort_key(graph: &TaskGraph, id: Uuid) -> (u8, String, Uuid) {
    let node = graph.nodes.get(&id);
    let priority = match node.map(|node| node.priority).unwrap_or(TaskPriority::Low) {
        TaskPriority::Critical => 0,
        TaskPriority::High => 1,
        TaskPriority::Medium => 2,
        TaskPriority::Low => 3,
    };
    (
        priority,
        node.map(|node| node.title.clone()).unwrap_or_default(),
        id,
    )
}
