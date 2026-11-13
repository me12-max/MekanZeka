// ============================================================
// bridge/api/github.rs
//
// GitHub bağlantı ayarı (Flutter → Rust). Token YALNIZCA bellekte tutulur;
// kalıcı saklama Flutter'da flutter_secure_storage'dadır ve uygulama
// açılışında set_github_config ile yeniden verilir.
// ============================================================

use tracing::info;

/// Repo ("sahip/ad"), token ve workflow tetikleme için izinli dalları ayarlar.
/// Geçersiz girdide Türkçe hata döner; token loglanmaz.
pub fn set_github_config(
    repo: String,
    token: String,
    allowed_branches: Vec<String>,
) -> Result<(), String> {
    crate::github::set_config(&repo, &token, &allowed_branches)?;
    info!(repo = %repo.trim(), "GitHub bağlantısı yapılandırıldı");
    Ok(())
}

/// Bağlantıyı bellekten siler (çıkış / token silme).
pub fn clear_github_config() {
    crate::github::clear_config();
    info!("GitHub bağlantısı temizlendi");
}

/// Ayarlıysa repo adı (token asla döndürülmez).
pub fn get_github_repo() -> Option<String> {
    crate::github::configured_repo()
}

/// "Bağlantıyı test et": repo erişimi ve yazma izni için tek satır özet.
pub async fn test_github_connection() -> Result<String, String> {
    let cfg = crate::github::config()?;
    crate::github::client::test_connection(&cfg).await
}
