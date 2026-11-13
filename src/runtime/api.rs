// ============================================================
// src/runtime/api.rs
//
// RuntimeHandle — API/Agent/Workflow katmanının task göndermek için
// kullandığı tek giriş noktası.
//
//   submit()          → kuyruğa atar ve DÖNER (sonucu beklemez).
//   submit_and_wait() → kuyruğa atar ve task'ın SONUCUNU bekler
//                       (Completed → Ok, Failed/Cancelled/zaman aşımı → Err).
//
// submit_and_wait() olay veriyolu + persistence gerektirir; bunlar
// `with_observers()` ile bağlanır (`RuntimeBootstrap::runtime_handle()`
// bunu üretimde otomatik yapar).
// ============================================================

use std::sync::Arc;
use std::time::Duration;

use tokio::sync::{broadcast, mpsc};
use tokio::time::{Instant, MissedTickBehavior, interval, sleep_until};

use crate::errors::runtime::RuntimeError;
use crate::events::bus::{EventBus, SystemEvent};
use crate::events::task::TaskEvent;
use crate::persistence::engine::PersistenceEngine;
use crate::task::task::{TaskDefinition, TaskState};
use crate::types::ids::TaskId;

/// Persistence'ı yoklama aralığı (kaçırılan/gecikmiş olaylara karşı emniyet ağı).
const POLL_INTERVAL: Duration = Duration::from_millis(500);

#[derive(Clone)]
struct Observers {
    events: EventBus,
    persistence: Arc<PersistenceEngine>,
}

#[derive(Clone)]
pub struct RuntimeHandle {
    sender: mpsc::Sender<TaskDefinition>,
    observers: Option<Observers>,
}

enum TaskOutcome {
    Completed,
    Failed(String),
    Cancelled,
}

impl RuntimeHandle {
    pub fn new(sender: mpsc::Sender<TaskDefinition>) -> Self {
        Self {
            sender,
            observers: None,
        }
    }

    /// Task sonuçlarını izlemek için olay veriyolu + persistence bağlar.
    pub fn with_observers(mut self, events: EventBus, persistence: Arc<PersistenceEngine>) -> Self {
        self.observers = Some(Observers {
            events,
            persistence,
        });
        self
    }

    /// `submit_and_wait()` bu handle ile kullanılabilir mi?
    pub fn can_wait(&self) -> bool {
        self.observers.is_some()
    }

    pub async fn submit(&self, task: TaskDefinition) -> Result<(), RuntimeError> {
        self.sender
            .send(task)
            .await
            .map_err(|_| RuntimeError::QueueClosed)?;

        Ok(())
    }

    /// Task'ı gönderir ve terminal duruma ulaşana dek bekler.
    ///
    /// * `Completed`            → `Ok(())`
    /// * `Failed` (retry bitti) → `Err(TaskExecutionFailed)` + son hata mesajı
    /// * `Cancelled`            → `Err(TaskExecutionFailed)`
    /// * `wait_timeout` aşımı   → `Err(TaskExecutionFailed)`
    ///
    /// Retry sırasında (`Retrying`) beklemeye devam eder.
    pub async fn submit_and_wait(
        &self,
        task: TaskDefinition,
        wait_timeout: Duration,
    ) -> Result<(), RuntimeError> {
        let Some(obs) = &self.observers else {
            return Err(RuntimeError::TaskExecutionFailed {
                message: "bu RuntimeHandle task sonucunu izleyemiyor \
                          (olay veriyolu/persistence bağlı değil)"
                    .to_string(),
            });
        };

        let task_id = task.id;

        // Önce abone ol, sonra gönder: hızlı biten task'ın olayı kaçmasın.
        let mut rx = obs.events.subscribe();
        self.submit(task).await?;

        let deadline = Instant::now() + wait_timeout;
        let mut poll = interval(POLL_INTERVAL);
        poll.set_missed_tick_behavior(MissedTickBehavior::Delay);

        loop {
            let outcome = tokio::select! {
                _ = sleep_until(deadline) => {
                    return Err(RuntimeError::TaskExecutionFailed {
                        message: format!(
                            "task {} {} ms içinde sonuçlanmadı (bekleme zaman aşımı)",
                            task_id.0,
                            wait_timeout.as_millis()
                        ),
                    });
                }
                ev = rx.recv() => match ev {
                    Ok(SystemEvent::Task(TaskEvent::TaskCompleted { task_id: id }))
                        if id == task_id => Some(TaskOutcome::Completed),
                    Ok(SystemEvent::Task(TaskEvent::TaskFailed { task_id: id }))
                        if id == task_id => Some(Self::failure_outcome(obs, &task_id)),
                    Ok(SystemEvent::Task(TaskEvent::TaskCancelled { task_id: id }))
                        if id == task_id => Some(TaskOutcome::Cancelled),
                    Ok(_) => None,
                    // Olay kaçtı olabilir: kalıcı durumdan karar ver.
                    Err(broadcast::error::RecvError::Lagged(_)) => {
                        Self::outcome_from_persistence(obs, &task_id)
                    }
                    Err(broadcast::error::RecvError::Closed) => {
                        return Err(RuntimeError::QueueClosed);
                    }
                },
                _ = poll.tick() => Self::outcome_from_persistence(obs, &task_id),
            };

            match outcome {
                None => continue,
                Some(TaskOutcome::Completed) => return Ok(()),
                Some(TaskOutcome::Failed(reason)) => {
                    return Err(RuntimeError::TaskExecutionFailed {
                        message: format!("task {} başarısız: {reason}", task_id.0),
                    });
                }
                Some(TaskOutcome::Cancelled) => {
                    return Err(RuntimeError::TaskExecutionFailed {
                        message: format!("task {} iptal edildi", task_id.0),
                    });
                }
            }
        }
    }

    fn failure_outcome(obs: &Observers, task_id: &TaskId) -> TaskOutcome {
        let reason = obs
            .persistence
            .load_task(task_id)
            .ok()
            .flatten()
            .and_then(|p| p.last_error)
            .unwrap_or_else(|| "bilinmeyen hata".to_string());
        TaskOutcome::Failed(reason)
    }

    fn outcome_from_persistence(obs: &Observers, task_id: &TaskId) -> Option<TaskOutcome> {
        let persisted = obs.persistence.load_task(task_id).ok().flatten()?;
        match persisted.task.state {
            TaskState::Completed => Some(TaskOutcome::Completed),
            TaskState::Failed => Some(TaskOutcome::Failed(
                persisted
                    .last_error
                    .unwrap_or_else(|| "bilinmeyen hata".to_string()),
            )),
            TaskState::Cancelled => Some(TaskOutcome::Cancelled),
            _ => None,
        }
    }
}
