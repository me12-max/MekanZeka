//! Araç zinciri / MSRV tutarlılığı.
//!
//! - `Cargo.toml` `rust-version` ile `ci.yml` `MSRV` AYNI olmalı.
//! - Tüm workflow'larda `RUST_VERSION` AYNI olmalı ve MSRV'den küçük olmamalı.
//! - Kaynakta `if let … && let …` (let-chain, Rust 1.88) varsa MSRV >= 1.88;
//!   edition 2024 için en az 1.85. Böylece MSRV yanlışlıkla düşük yazılamaz.

use std::fs;
use std::path::{Path, PathBuf};

fn root() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
}

/// "1.88" / "1.99.1" → (major, minor, patch).
fn parse_version(s: &str) -> (u32, u32, u32) {
    let mut it = s.trim().trim_matches(['\'', '"']).split('.');
    let mut n = || it.next().and_then(|p| p.parse().ok()).unwrap_or(0);
    (n(), n(), n())
}

/// `anahtar = "deger"` / `anahtar: 'deger'` satırından değeri çıkarır.
fn value_of(text: &str, key: &str) -> Option<String> {
    text.lines().find_map(|l| {
        let l = l.trim();
        let rest = l.strip_prefix(key)?;
        let rest = rest.trim_start().strip_prefix(['=', ':'])?;
        Some(rest.trim().trim_matches(['\'', '"']).to_string())
    })
}

fn msrv() -> String {
    let cargo = fs::read_to_string(root().join("Cargo.toml")).unwrap();
    value_of(&cargo, "rust-version").expect("Cargo.toml rust-version yok")
}

fn workflow_texts() -> Option<Vec<(String, String)>> {
    let dir = root().join(".github").join("workflows");
    let entries = fs::read_dir(dir).ok()?;
    let mut out = Vec::new();
    for e in entries.flatten() {
        let p = e.path();
        if p.extension().is_some_and(|x| x == "yml" || x == "yaml") {
            let name = p.file_name().unwrap().to_string_lossy().into_owned();
            out.push((name, fs::read_to_string(&p).unwrap()));
        }
    }
    Some(out)
}

fn rust_sources(dir: &Path, out: &mut Vec<PathBuf>) {
    let Ok(entries) = fs::read_dir(dir) else {
        return;
    };
    for e in entries.flatten() {
        let p = e.path();
        if p.is_dir() {
            rust_sources(&p, out);
        } else if p.extension().is_some_and(|x| x == "rs") {
            out.push(p);
        }
    }
}

#[test]
fn cargo_rust_version_matches_ci_msrv() {
    let Some(wfs) = workflow_texts() else {
        return; // .github yoksa (ör. kaynak arşivi) atla
    };
    // MSRV'yi tanımlayan workflow(lar): dosya adına bağlı kalma, hepsini tara.
    let found: Vec<(String, String)> = wfs
        .iter()
        .filter_map(|(n, t)| value_of(t, "MSRV").map(|v| (n.clone(), v)))
        .collect();
    let names: Vec<&str> = wfs.iter().map(|(n, _)| n.as_str()).collect();
    assert!(
        !found.is_empty(),
        "hiçbir workflow'da `MSRV: '…'` yok (taranan: {names:?}); ci.yml güncel mi?"
    );
    for (name, v) in &found {
        assert_eq!(
            parse_version(&msrv()),
            parse_version(v),
            "Cargo.toml rust-version ({}) ile {name} MSRV ({v}) farklı",
            msrv()
        );
    }
}

#[test]
fn all_workflows_pin_the_same_toolchain_not_below_msrv() {
    let Some(wfs) = workflow_texts() else {
        return;
    };
    let mut versions = Vec::new();
    for (name, text) in &wfs {
        if let Some(v) = value_of(text, "RUST_VERSION") {
            versions.push((name.clone(), v));
        }
    }
    assert!(
        !versions.is_empty(),
        "hiçbir workflow RUST_VERSION sabitlemiyor"
    );
    let first = parse_version(&versions[0].1);
    for (name, v) in &versions {
        assert_eq!(
            parse_version(v),
            first,
            "{name}: RUST_VERSION ({v}) diğerlerinden ({}) farklı",
            versions[0].1
        );
    }
    assert!(
        first >= parse_version(&msrv()),
        "RUST_VERSION MSRV'den ({}) düşük olamaz",
        msrv()
    );
}

#[test]
fn msrv_is_not_below_what_the_source_requires() {
    let declared = parse_version(&msrv());
    // edition 2024 tabanı.
    assert!(declared >= (1, 85, 0), "edition 2024 için en az 1.85");

    // Let-chain (1.88): desen, bu dosyanın kendisini yakalamasın diye parçalı.
    let needle = format!("{}let ", "&& ");
    let mut files = Vec::new();
    rust_sources(&root().join("src"), &mut files);
    let me = Path::new(file!()).file_name().unwrap().to_owned();
    let users: Vec<String> = files
        .iter()
        .filter(|p| p.file_name() != Some(me.as_os_str()))
        .filter(|p| fs::read_to_string(p).is_ok_and(|t| t.contains(&needle)))
        .map(|p| p.display().to_string())
        .collect();
    if !users.is_empty() {
        assert!(
            declared >= (1, 88, 0),
            "let-chain kullanılıyor ({} dosya, örn. {}) → rust-version >= 1.88 olmalı",
            users.len(),
            users[0]
        );
    }
}

#[test]
fn version_parser_and_value_reader_work() {
    assert_eq!(parse_version("1.88"), (1, 88, 0));
    assert_eq!(parse_version("'1.99.1'"), (1, 99, 1));
    assert!(parse_version("1.100") > parse_version("1.99.1"));
    assert_eq!(
        value_of("a = 1\nrust-version = \"1.88\"\n", "rust-version").as_deref(),
        Some("1.88")
    );
    assert_eq!(
        value_of("env:\n  MSRV: '1.88'\n", "MSRV").as_deref(),
        Some("1.88")
    );
    assert_eq!(value_of("x = 1", "rust-version"), None);
}
