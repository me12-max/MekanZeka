use std::sync::{Arc, OnceLock};

use dashmap::DashMap;

use tokio_util::sync::CancellationToken;

use crate::types::ids::TaskId;

#[derive(Clone)]
pub struct CancellationRegistry {
    tokens: Arc<DashMap<TaskId, CancellationToken>>,
}

impl Default for CancellationRegistry {
    fn default() -> Self {
        Self::new()
    }
}

impl CancellationRegistry {
    pub fn new() -> Self {
        Self {
            tokens: Arc::new(DashMap::new()),
        }
    }

    pub fn register(&self, task_id: TaskId) -> CancellationToken {
        let token = CancellationToken::new();

        self.tokens.insert(task_id, token.clone());

        token
    }

    /// Süreç genelinde paylaşılan kayıt. Worker'lar token'ı buraya kaydeder;
    /// REST/uzak iptal buradan sinyal verir. (Worker kendi mesaj döngüsünde
    /// task'ı beklediği için iptal mesajı kanaldan zamanında işlenemez.)
    pub fn global() -> Self {
        static GLOBAL: OnceLock<CancellationRegistry> = OnceLock::new();
        GLOBAL.get_or_init(Self::new).clone()
    }

    /// Çalışan task varsa token'ını iptal eder; iptal sinyali verildiyse `true`.
    pub fn cancel(&self, task_id: &TaskId) -> bool {
        match self.tokens.get(task_id) {
            Some(token) => {
                token.cancel();
                true
            }
            None => false,
        }
    }

    pub fn remove(&self, task_id: &TaskId) {
        self.tokens.remove(task_id);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn cancel_signals_a_registered_task_and_reports_it() {
        let registry = CancellationRegistry::new();
        let id = TaskId(uuid::Uuid::new_v4());
        let token = registry.register(id);

        assert!(!token.is_cancelled());
        assert!(registry.cancel(&id), "kayıtlı task için true dönmeli");
        assert!(token.is_cancelled());
    }

    #[test]
    fn cancel_of_unknown_task_returns_false() {
        let registry = CancellationRegistry::new();
        assert!(!registry.cancel(&TaskId(uuid::Uuid::new_v4())));
    }

    #[test]
    fn global_registry_is_shared() {
        let id = TaskId(uuid::Uuid::new_v4());
        let token = CancellationRegistry::global().register(id);
        assert!(CancellationRegistry::global().cancel(&id));
        assert!(token.is_cancelled());
        CancellationRegistry::global().remove(&id);
    }
}
