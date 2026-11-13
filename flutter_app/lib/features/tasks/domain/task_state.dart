/// Rust `TaskState` enum'unun Dart tarafındaki sözleşmesi (src/task/task.rs).
///
/// Durumlar `format!("{:?}")` ile string olarak gelir; ekranlar bu dosyadaki
/// kümeleri kullanır, böylece yeni bir durum tek yerden eklenir.
library;

/// Henüz bitmemiş (kuyrukta ya da çalışan) durumlar.
const Set<String> kActiveTaskStates = {
  'Created',
  'Persisted',
  'Queued',
  'Scheduled',
  'Executing',
  'Retrying',
};

/// Onay bekleyen görevlerin olası durum adları.
const Set<String> kApprovalTaskStates = {
  'WaitingApproval',
  'AwaitingApproval',
  'PendingApproval',
  'ApprovalRequired',
};

/// Bitmiş durumlar — iptal edilemez.
const Set<String> kTerminalTaskStates = {'Completed', 'Failed', 'Cancelled'};

/// İptal edilebilir mi? (Rust `cancel_task` yalnızca bitmemiş task'ı iptal eder.)
bool isTaskCancellable(String state) =>
    kActiveTaskStates.contains(state) || kApprovalTaskStates.contains(state);
