use mekanzeka_intent::{
    schedule_execution, DependencyBlockKind, DependencyKind, TaskGraph, TaskNode, TaskPriority,
    TaskRole, TaskStatus,
};

fn add_task(
    graph: &mut TaskGraph,
    title: &str,
    status: TaskStatus,
    priority: TaskPriority,
) -> uuid::Uuid {
    let mut node = TaskNode::new(TaskRole::Implement, title);
    node.status = status;
    node.priority = priority;
    graph.add_node(node)
}

#[test]
fn finish_to_start_dependency_waits_until_predecessor_is_done() {
    let mut graph = TaskGraph::new();
    let first = add_task(&mut graph, "A", TaskStatus::Pending, TaskPriority::Medium);
    let second = add_task(&mut graph, "B", TaskStatus::Pending, TaskPriority::Medium);
    graph
        .add_edge(first, second, DependencyKind::FinishToStart)
        .unwrap();

    let schedule = schedule_execution(&graph, 4).unwrap();
    assert_eq!(schedule.ready_tasks, vec![first]);
    assert_eq!(schedule.waiting_tasks, vec![second]);

    graph.set_status(first, TaskStatus::Done).unwrap();
    let schedule = schedule_execution(&graph, 4).unwrap();
    assert_eq!(schedule.ready_tasks, vec![second]);
    assert!(schedule.waiting_tasks.is_empty());
}

#[test]
fn failed_hard_dependency_blocks_downstream_task() {
    let mut graph = TaskGraph::new();
    let first = add_task(&mut graph, "A", TaskStatus::Failed, TaskPriority::Medium);
    let second = add_task(&mut graph, "B", TaskStatus::Pending, TaskPriority::Medium);
    graph
        .add_edge(first, second, DependencyKind::FinishToStart)
        .unwrap();

    let schedule = schedule_execution(&graph, 4).unwrap();
    assert!(schedule.ready_tasks.is_empty());
    assert_eq!(schedule.blocked_tasks.len(), 1);
    assert_eq!(schedule.blocked_tasks[0].task_id, second);
    assert_eq!(schedule.blocked_tasks[0].dependency_id, first);
    assert_eq!(schedule.blocked_tasks[0].kind, DependencyBlockKind::Failed);
}

#[test]
fn skipped_hard_dependency_does_not_count_as_success() {
    let mut graph = TaskGraph::new();
    let first = add_task(&mut graph, "A", TaskStatus::Skipped, TaskPriority::Medium);
    let second = add_task(&mut graph, "B", TaskStatus::Pending, TaskPriority::Medium);
    graph
        .add_edge(first, second, DependencyKind::FinishToStart)
        .unwrap();

    let schedule = schedule_execution(&graph, 4).unwrap();
    assert_eq!(schedule.blocked_tasks[0].kind, DependencyBlockKind::Skipped);
}

#[test]
fn soft_dependency_does_not_block_readiness() {
    let mut graph = TaskGraph::new();
    let first = add_task(&mut graph, "A", TaskStatus::Pending, TaskPriority::Medium);
    let second = add_task(&mut graph, "B", TaskStatus::Pending, TaskPriority::Medium);
    graph.add_edge(first, second, DependencyKind::Soft).unwrap();

    let schedule = schedule_execution(&graph, 4).unwrap();
    assert_eq!(schedule.ready_tasks.len(), 2);
    assert!(schedule.waiting_tasks.is_empty());
}

#[test]
fn parent_child_edge_does_not_act_as_finish_to_start_dependency() {
    let mut graph = TaskGraph::new();
    let parent = add_task(
        &mut graph,
        "Parent",
        TaskStatus::Pending,
        TaskPriority::Medium,
    );
    let child = add_task(
        &mut graph,
        "Child",
        TaskStatus::Pending,
        TaskPriority::Medium,
    );
    graph
        .add_edge(parent, child, DependencyKind::ParentChild)
        .unwrap();

    let schedule = schedule_execution(&graph, 4).unwrap();
    assert_eq!(schedule.ready_tasks.len(), 2);
}

#[test]
fn parallelism_limit_defers_otherwise_ready_tasks_deterministically() {
    let mut graph = TaskGraph::new();
    let low = add_task(&mut graph, "Low", TaskStatus::Pending, TaskPriority::Low);
    let high = add_task(&mut graph, "High", TaskStatus::Pending, TaskPriority::High);
    let critical = add_task(
        &mut graph,
        "Critical",
        TaskStatus::Pending,
        TaskPriority::Critical,
    );

    let schedule = schedule_execution(&graph, 1).unwrap();
    assert_eq!(schedule.ready_tasks, vec![critical]);
    assert_eq!(schedule.deferred_ready_tasks.len(), 2);
    assert_eq!(schedule.deferred_ready_tasks[0], high);
    assert_eq!(schedule.deferred_ready_tasks[1], low);
}

#[test]
fn running_tasks_are_reported_and_not_scheduled_twice() {
    let mut graph = TaskGraph::new();
    let running = add_task(
        &mut graph,
        "Running",
        TaskStatus::Running,
        TaskPriority::High,
    );
    let pending = add_task(
        &mut graph,
        "Pending",
        TaskStatus::Pending,
        TaskPriority::Medium,
    );

    let schedule = schedule_execution(&graph, 2).unwrap();
    assert_eq!(schedule.running_tasks, vec![running]);
    assert_eq!(schedule.ready_tasks, vec![pending]);
}

#[test]
fn zero_parallelism_is_rejected() {
    let graph = TaskGraph::new();
    assert!(schedule_execution(&graph, 0).is_err());
}

#[test]
fn explicitly_blocked_tasks_are_reported_separately() {
    let mut graph = TaskGraph::new();
    let blocked = add_task(
        &mut graph,
        "Blocked",
        TaskStatus::Blocked,
        TaskPriority::Medium,
    );

    let schedule = schedule_execution(&graph, 1).unwrap();
    assert_eq!(schedule.already_blocked_tasks, vec![blocked]);
    assert!(schedule.blocked_tasks.is_empty());
}
