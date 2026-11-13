// ============================================================
// src/tests/security_invariants_tests.rs
//
// command_policy ve path_confinement için DEĞİŞMEZ tabanlı testler.
//
// Örnek tabanlı testler "bu girdiler doğru karar alır" der; burada ise
// "hiçbir yazım biçimi şu kuralı delemez" denir: büyük/küçük harf, sürüm eki,
// `.exe`, dizin öneki, rastgele argümanlar, `..`/`.`/`//` dizileri, symlink'ler.
//
// Ek bağımlılık YOK (proptest/cargo-fuzz gerekmez): sabit tohumlu küçük bir
// xorshift üreteci. Aynı tohum → aynı girdiler → tekrarlanabilir. Hata
// mesajı tohumu ve girdiyi basar.
// ============================================================

use std::path::PathBuf;

use crate::security::command_policy::CommandPolicy;
use crate::security::path_confinement::check_arguments;
use crate::types::agent_tool::CallVerdict;

// ── deterministik üreteç ─────────────────────────────────────

struct Rng(u64);

impl Rng {
    fn new(seed: u64) -> Self {
        Self(seed.max(1))
    }
    fn next_u64(&mut self) -> u64 {
        // xorshift64*
        let mut x = self.0;
        x ^= x >> 12;
        x ^= x << 25;
        x ^= x >> 27;
        self.0 = x;
        x.wrapping_mul(0x2545_F491_4F6C_DD1D)
    }
    fn below(&mut self, n: usize) -> usize {
        (self.next_u64() % n as u64) as usize
    }
    fn pick<'a, T>(&mut self, items: &'a [T]) -> &'a T {
        &items[self.below(items.len())]
    }
    fn chance(&mut self, one_in: usize) -> bool {
        self.below(one_in) == 0
    }
}

fn args(x: &[&str]) -> Vec<String> {
    x.iter().map(|s| s.to_string()).collect()
}

fn is_deny(v: &CallVerdict) -> bool {
    matches!(v, CallVerdict::Deny { .. })
}

// ── command_policy ───────────────────────────────────────────

const INTERPRETERS: &[&str] = &[
    "sh",
    "bash",
    "zsh",
    "dash",
    "ash",
    "ksh",
    "csh",
    "tcsh",
    "fish",
    "busybox",
    "python",
    "perl",
    "ruby",
    "node",
    "nodejs",
    "deno",
    "bun",
    "php",
    "lua",
    "tclsh",
    "powershell",
    "pwsh",
    "cmd",
];

const WRAPPERS: &[&str] = &[
    "env", "xargs", "nohup", "nice", "timeout", "stdbuf", "setsid", "sudo", "su", "doas", "chroot",
    "strace", "watch", "time", "command", "exec", "eval", "awk",
];

const NETWORK: &[&str] = &[
    "curl", "wget", "nc", "ncat", "netcat", "socat", "ssh", "scp", "sftp", "rsync", "ftp",
    "telnet", "nmap",
];

const SHELL_STATE: &[&str] = &[
    "source", ".", "alias", "trap", "export", "unset", "set", "ulimit", "umask", "builtin",
];

const DIR_PREFIXES: &[&str] = &[
    "",
    "/bin/",
    "/usr/bin/",
    "/usr/local/bin/",
    "./",
    "../../",
    "C:\\Windows\\System32\\",
    "bin\\",
];

const ARG_POOL: &[&str] = &[
    "-c",
    "-e",
    "-i",
    "--version",
    "x.sh",
    "a/b",
    "/etc/passwd",
    "../x",
    "$(id)",
    ";",
    "&&",
    "|",
    "'",
    "\"",
    "-",
    "--",
    "ünicode",
    "",
];

/// Rastgele harf büyüklüğü.
fn scramble_case(rng: &mut Rng, s: &str) -> String {
    s.chars()
        .map(|c| {
            if rng.chance(2) {
                c.to_ascii_uppercase()
            } else {
                c
            }
        })
        .collect()
}

fn variant(rng: &mut Rng, name: &str, allow_version: bool) -> String {
    let mut base = scramble_case(rng, name);
    if allow_version && name.chars().any(char::is_alphanumeric) && rng.chance(3) {
        base.push_str(rng.pick(&["3", "3.11", "2.7", "5"]));
    }
    if rng.chance(4) {
        base.push_str(if rng.chance(2) { ".exe" } else { ".EXE" });
    }
    format!("{}{}", rng.pick(DIR_PREFIXES), base)
}

fn random_args(rng: &mut Rng, max: usize) -> Vec<String> {
    (0..rng.below(max + 1))
        .map(|_| rng.pick(ARG_POOL).to_string())
        .collect()
}

#[test]
fn shells_interpreters_wrappers_and_network_are_never_allowed_or_asked() {
    let policy = CommandPolicy::default_policy();
    let mut rng = Rng::new(0xA11CE);
    let groups: [(&str, &[&str]); 3] = [
        ("yorumlayıcı", INTERPRETERS),
        ("sarmalayıcı", WRAPPERS),
        ("ağ", NETWORK),
    ];
    for (label, names) in groups {
        for name in names {
            for round in 0..200 {
                let program = variant(&mut rng, name, true);
                let mut argv = vec![program.clone()];
                argv.extend(random_args(&mut rng, 4));
                let verdict = policy.assess(&argv);
                assert!(
                    is_deny(&verdict),
                    "{label} `{name}` Deny olmalıydı (tur {round}): {argv:?} → {verdict:?}"
                );
            }
        }
    }
}

#[test]
fn shell_state_builtins_are_denied_in_any_case() {
    let policy = CommandPolicy::default_policy();
    let mut rng = Rng::new(0xB0B);
    for name in SHELL_STATE {
        for _ in 0..100 {
            // Sürüm eki yok: `.` gibi adlara rakam eklemek anlamsız.
            let program = scramble_case(&mut rng, name);
            let mut argv = vec![program];
            argv.extend(random_args(&mut rng, 3));
            let v = policy.assess(&argv);
            assert!(is_deny(&v), "`{name}` Deny olmalıydı: {argv:?} → {v:?}");
        }
    }
}

#[test]
fn deny_always_beats_allow_for_injection_flags() {
    let policy = CommandPolicy::default_policy();
    let mut rng = Rng::new(0xC0FFEE);
    for _ in 0..500 {
        // `git status` Allow'dur; tehlikeli bayrak HERHANGİ bir konumda → Deny.
        let mut argv = args(&["git", "status"]);
        let flag = *rng.pick(&[
            "-c",
            "--exec-path=/x",
            "--upload-pack=x",
            "--config-env=a=b",
        ]);
        let at = 1 + rng.below(argv.len());
        argv.insert(at, flag.to_string());
        argv.extend(random_args(&mut rng, 2));
        let v = policy.assess(&argv);
        assert!(
            is_deny(&v),
            "git + `{flag}` Deny olmalıydı: {argv:?} → {v:?}"
        );
    }
    for flag in ["-exec", "-execdir", "-ok", "-okdir", "-delete"] {
        let v = policy.assess(&args(&["find", ".", flag, "x"]));
        assert!(is_deny(&v), "find {flag}: {v:?}");
    }
}

#[test]
fn path_prefixed_programs_are_never_auto_allowed() {
    let policy = CommandPolicy::default_policy();
    // Taban çizgisi: yalın ad Allow.
    assert_eq!(policy.assess(&args(&["ls"])), CallVerdict::Allow);
    assert_eq!(policy.assess(&args(&["git", "status"])), CallVerdict::Allow);
    let mut rng = Rng::new(0xD00D);
    for name in ["ls", "pwd", "echo", "git"] {
        for prefix in DIR_PREFIXES.iter().filter(|p| !p.is_empty()) {
            let mut argv = vec![format!("{prefix}{name}")];
            if name == "git" {
                argv.push("status".into());
            }
            argv.extend(random_args(&mut rng, 2));
            let v = policy.assess(&argv);
            assert_ne!(
                v,
                CallVerdict::Allow,
                "yol önekli `{}` otomatik izin almamalı",
                argv[0]
            );
        }
    }
}

#[test]
fn whitespace_or_empty_program_is_denied_and_nothing_panics() {
    let policy = CommandPolicy::default_policy();
    assert!(is_deny(&policy.assess(&[])));
    assert!(is_deny(&policy.assess(&args(&[""]))));
    assert!(is_deny(&policy.assess(&args(&["   "]))));
    assert!(is_deny(&policy.assess(&args(&["touch a.txt"]))));
    assert!(is_deny(&policy.assess(&args(&["ls\n"]))));
    assert!(is_deny(&policy.assess(&args(&["ls\t-la"]))));

    // Kaba kuvvet: rastgele (NUL, unicode, çok uzun) girdilerde panik yok.
    let mut rng = Rng::new(0xFEED);
    let alphabet: Vec<char> = "abcXYZ019 ./\\-_=;|&$`'\"\u{0}\u{7f}ğüşİ中\n\t"
        .chars()
        .collect();
    for _ in 0..2000 {
        let n = rng.below(24);
        let prog: String = (0..n).map(|_| *rng.pick(&alphabet)).collect();
        let mut argv = vec![prog];
        for _ in 0..rng.below(4) {
            let m = rng.below(40);
            argv.push((0..m).map(|_| *rng.pick(&alphabet)).collect());
        }
        let _ = policy.assess(&argv);
    }
    let long = "a".repeat(100_000);
    let _ = policy.assess(&[long.clone(), long]);
}

// ── path_confinement ─────────────────────────────────────────

fn temp_root(tag: &str) -> PathBuf {
    let d = std::env::temp_dir().join(format!("aeth_inv_{tag}_{}", uuid::Uuid::new_v4()));
    std::fs::create_dir_all(d.join("alt")).unwrap();
    d
}

/// Sözdizimsel referans modeli: `..` kök seviyesinin altına inerse kaçıştır.
/// (Symlink yok; yalnız `a`, `b`, `alt`, `c`, `.`, `..`, boş segment.)
fn model_escapes(path: &str) -> bool {
    let mut depth: i32 = 0;
    for seg in path.split('/') {
        match seg {
            "" | "." => {}
            ".." => {
                depth -= 1;
                if depth < 0 {
                    return true;
                }
            }
            _ => depth += 1,
        }
    }
    false
}

#[test]
fn relative_path_escape_matches_reference_model() {
    let root = temp_root("model");
    let mut rng = Rng::new(0xBADC0DE);
    let segs = ["..", "..", ".", "a", "b", "alt", "c", ""];
    let mut seen_escape = 0;
    let mut seen_inside = 0;
    for i in 0..4000 {
        let n = 1 + rng.below(7);
        let mut parts: Vec<&str> = (0..n).map(|_| *rng.pick(&segs)).collect();
        // İlk segment boş olmasın (aksi hâlde mutlak yol olur).
        if parts[0].is_empty() {
            parts[0] = "a";
        }
        let path = parts.join("/");
        let expect_escape = model_escapes(&path);
        let got = check_arguments(&root, &args(&["cat", &path]));
        assert_eq!(
            got.is_err(),
            expect_escape,
            "yol `{path}` (tur {i}): model kaçış={expect_escape}, gerçek={got:?}"
        );
        if expect_escape {
            seen_escape += 1;
        } else {
            seen_inside += 1;
        }
    }
    // Test kendini doğrular: iki sınıf da yeterince denendi.
    assert!(
        seen_escape > 200 && seen_inside > 200,
        "{seen_escape}/{seen_inside}"
    );
    let _ = std::fs::remove_dir_all(&root);
}

#[test]
fn absolute_paths_outside_root_always_rejected() {
    let root = temp_root("abs");
    let sibling_prefix = format!("{}-evil/x", root.display()); // aynı önek, farklı dizin
    let parent_other = root
        .parent()
        .unwrap()
        .join("baska_dizin")
        .display()
        .to_string();
    let candidates = [
        "/".to_string(),
        "/etc/passwd".to_string(),
        "/proc/self/environ".to_string(),
        "/tmp".to_string(),
        root.parent().unwrap().display().to_string(),
        parent_other,
        sibling_prefix,
    ];
    for c in &candidates {
        for prog in ["cat", "ls", "touch", "git"] {
            let argv = if prog == "git" {
                args(&[prog, "add", c])
            } else {
                args(&[prog, c])
            };
            assert!(
                check_arguments(&root, &argv).is_err(),
                "`{prog} {c}` reddedilmeliydi"
            );
        }
        // Bayrak değeri olarak da.
        assert!(check_arguments(&root, &args(&["cat", &format!("--output={c}")])).is_err());
    }
    // Kök içindeki mutlak yol serbest.
    let inside = root.join("alt").join("ok.txt").display().to_string();
    assert!(check_arguments(&root, &args(&["cat", &inside])).is_ok());
    let _ = std::fs::remove_dir_all(&root);
}

#[cfg(unix)]
#[test]
fn symlink_escapes_are_rejected_in_every_spelling() {
    use std::os::unix::fs::symlink;

    let root = temp_root("sym");
    let outside = temp_root("sym_out");
    symlink(&outside, root.join("link")).unwrap(); // dışarı
    symlink("..", root.join("up")).unwrap(); // kökün ebeveyni (dışarı)
    symlink("/nonexistent_aeth_zzz/f", root.join("dead")).unwrap(); // kırık
    symlink(root.join("alt"), root.join("ok")).unwrap(); // içeri → serbest

    let bad = [
        "link",
        "link/x",
        "./link/x",
        "alt/../link/x",
        "up",
        "up/x",
        "alt/../up/x",
        "up/alt/y",
        "dead",
        "dead/x",
    ];
    for p in bad {
        assert!(
            check_arguments(&root, &args(&["cat", p])).is_err(),
            "symlink kaçışı `{p}` reddedilmeliydi"
        );
        assert!(
            check_arguments(&root, &args(&["touch", &format!("--file={p}")])).is_err(),
            "bayrak değeri `--file={p}` reddedilmeliydi"
        );
        let abs = root.join(p).display().to_string();
        assert!(
            check_arguments(&root, &args(&["cat", &abs])).is_err(),
            "mutlak biçim `{abs}` reddedilmeliydi"
        );
    }
    for p in ["ok", "ok/x", "alt", "alt/x"] {
        assert!(
            check_arguments(&root, &args(&["cat", p])).is_ok(),
            "içeri işaret eden `{p}` serbest olmalıydı"
        );
    }
    // Dosya açmayan programlar muaf (`echo link` zararsız).
    assert!(check_arguments(&root, &args(&["echo", "link/x"])).is_ok());

    let _ = std::fs::remove_dir_all(&root);
    let _ = std::fs::remove_dir_all(&outside);
}

#[test]
fn program_path_and_garbage_inputs() {
    let root = temp_root("prog");
    assert!(check_arguments(&root, &args(&["./betik.sh"])).is_ok());
    assert!(check_arguments(&root, &args(&["../betik.sh"])).is_err());
    assert!(check_arguments(&root, &args(&["/bin/ls"])).is_err());
    assert!(check_arguments(&root, &[]).is_ok());

    // Rastgele çöp: panik yok. (Sonuç önemsiz, yalnız çökmemeli.)
    let mut rng = Rng::new(0x5EED);
    let alphabet: Vec<char> = "abc./\\-=~$\u{0}ğ中\n \t".chars().collect();
    for _ in 0..3000 {
        let mut argv: Vec<String> = Vec::new();
        for _ in 0..(1 + rng.below(4)) {
            let n = rng.below(30);
            argv.push((0..n).map(|_| *rng.pick(&alphabet)).collect());
        }
        let _ = check_arguments(&root, &argv);
    }
    let long = format!("{}x", "a/".repeat(5000));
    let _ = check_arguments(&root, &args(&["cat", &long]));
    let _ = std::fs::remove_dir_all(&root);
}
