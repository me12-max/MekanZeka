// ============================================================
// src/worker/manager.rs  (v4)
//
// Faz 4 Düzeltmesi:
//
// [SORUN E] WorkerSupervisor entegre edildi.
//   spawn_workers() → WorkerSupervisor::spawn_initial()
//   Supervisor senders'ı tutar, dispatcher bunları kullanır.
//   start_supervision() arka plan izleme döngüsünü başlatır.
// ============================================================

use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::{Arc, RwLock};

use tokio::sync::{mpsc, watch};

use crate::events::bus::EventBus;
use crate::persistence::engine::PersistenceEngine;
use crate::task::queue::PriorityTaskQueue;
use crate::wasm::WasmExecutor;
use crate::worker::message::WorkerMessage;
use crate::worker::supervisor::{WorkerSpawnParams, WorkerSupervisor};

#[derive(Clone)]
pub struct WorkerHandle {
    pub sender: mpsc::Sender<WorkerMessage>,
}

pub struct WorkerManager {
    /// Supervisor izleme döngüsü için shutdown sender
    shutdown_tx: watch::Sender<bool>,
    /// Dispatcher için round-robin index
    index: AtomicUsize,
    /// Worker sender'ları — dispatcher bunları kullanır
    /// Supervisor ile paylaşılır — yeniden doğan worker'lar burada görünür.
    senders: Arc<RwLock<Vec<mpsc::Sender<WorkerMessage>>>>,
}

impl Default for WorkerManager {
    fn default() -> Self {
        Self::new()
    }
}

impl WorkerManager {
    pub fn new() -> Self {
        let (shutdown_tx, _) = watch::channel(false);
        Self {
            shutdown_tx,
            index: AtomicUsize::new(0),
            senders: Arc::new(RwLock::new(Vec::new())),
        }
    }

    /// Worker'ları spawn et ve supervisor'ı arka planda başlat.
    pub fn spawn_workers(
        &mut self,
        count: usize,
        channel_capacity: usize,
        engine: Arc<dyn WasmExecutor>,
        events: EventBus,
        persistence: Arc<PersistenceEngine>,
        retry_queue: Arc<PriorityTaskQueue>,
    ) {
        let params = WorkerSpawnParams {
            channel_capacity,
            engine,
            events,
            persistence,
            retry_queue,
        };

        let mut supervisor = WorkerSupervisor::new(params, count);

        supervisor.spawn_initial();

        // Dispatcher için sender'ları al
        self.senders = supervisor.shared_senders();

        // Supervisor izleme döngüsünü arka planda başlat
        let shutdown_rx = self.shutdown_tx.subscribe();

        tokio::spawn(async move {
            supervisor.run(shutdown_rx).await;
        });
    }

    /// Worker seçimi: kapalı (çökmüş) worker'ları atlar; canlılar arasında
    /// en boş kanalı seçer, eşitlikte round-robin sırası korunur.
    /// Canlı worker yoksa `None` (dispatcher bekleyip yeniden dener).
    pub fn next_worker(&self) -> Option<WorkerHandle> {
        let senders = self.senders.read().unwrap_or_else(|p| p.into_inner());
        let n = senders.len();
        if n == 0 {
            return None;
        }

        let start = self.index.fetch_add(1, Ordering::Relaxed);
        let mut best: Option<&mpsc::Sender<WorkerMessage>> = None;
        for offset in 0..n {
            let candidate = &senders[(start + offset) % n];
            if candidate.is_closed() {
                continue;
            }
            match best {
                Some(b) if b.capacity() >= candidate.capacity() => {}
                _ => best = Some(candidate),
            }
        }

        best.map(|sender| WorkerHandle {
            sender: sender.clone(),
        })
    }

    /// Tüm worker'lara Shutdown mesajı gönder.
    pub async fn send_shutdown_all(&self) {
        // Önce supervisor'a shutdown sinyali ver
        let _ = self.shutdown_tx.send(true);

        // Sonra her worker'a mesaj gönder
        // Kilidi await boyunca tutma: önce anlık görüntü al.
        let senders: Vec<_> = self
            .senders
            .read()
            .unwrap_or_else(|p| p.into_inner())
            .clone();
        for sender in &senders {
            let _ = sender.send(WorkerMessage::Shutdown).await;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn next_worker_skips_closed_senders() {
        let manager = WorkerManager::new();
        let (dead_tx, dead_rx) = mpsc::channel::<WorkerMessage>(4);
        let (live_tx, _live_rx) = mpsc::channel::<WorkerMessage>(4);
        drop(dead_rx); // çökmüş worker: alıcı düştü → kanal kapalı
        manager.senders.write().unwrap().extend([dead_tx, live_tx]);

        for _ in 0..6 {
            let w = manager.next_worker().expect("canlı worker seçilmeli");
            assert!(!w.sender.is_closed());
        }
    }

    #[test]
    fn next_worker_is_none_when_all_closed() {
        let manager = WorkerManager::new();
        let (tx, rx) = mpsc::channel::<WorkerMessage>(1);
        drop(rx);
        manager.senders.write().unwrap().push(tx);
        assert!(manager.next_worker().is_none());
    }
}
