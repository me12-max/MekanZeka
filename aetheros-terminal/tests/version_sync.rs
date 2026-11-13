//! Sürüm hijyeni: Cargo.toml sürümü ile belgeler/kaynak başlığı ayrışmamalı.
//! (README 0.9.2, Cargo 0.9.4 gibi "version drift" CI'da burada kırılır.)

use std::fs;
use std::path::Path;

const VERSION: &str = env!("CARGO_PKG_VERSION");

fn read(rel: &str) -> String {
    let p = Path::new(env!("CARGO_MANIFEST_DIR")).join(rel);
    fs::read_to_string(&p).unwrap_or_else(|e| panic!("{} okunamadı: {e}", p.display()))
}

#[test]
fn readme_title_matches_cargo_version() {
    let readme = read("README.md");
    let first = readme.lines().next().unwrap_or_default();
    assert!(
        first.contains(VERSION),
        "README.md başlığı `{first}` Cargo sürümü {VERSION} ile uyuşmuyor"
    );
}

#[test]
fn lib_doc_header_matches_cargo_version() {
    let lib = read("src/lib.rs");
    let first = lib.lines().next().unwrap_or_default();
    assert!(
        first.contains(VERSION),
        "src/lib.rs başlığı `{first}` Cargo sürümü {VERSION} ile uyuşmuyor"
    );
}

#[test]
fn changelog_top_entry_matches_cargo_version() {
    let log = read("CHANGELOG.md");
    let top = log
        .lines()
        .find(|l| l.starts_with("## "))
        .expect("CHANGELOG.md'de sürüm başlığı yok");
    assert!(
        top.contains(VERSION),
        "CHANGELOG üst girdisi `{top}` Cargo sürümü {VERSION} ile uyuşmuyor"
    );
}
