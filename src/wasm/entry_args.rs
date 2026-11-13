// ============================================================
// src/wasm/entry_args.rs
//
// WASM giriş noktasına sayısal argüman verme.
//
// Sözdizimi (entrypoint alanında): `add(2,3)`  →  ad="add", args=[2,3].
// Argümanlar görevin `metadata.labels["wasm_args"]` etiketinde
// "2,3" olarak saklanır: TaskDefinition şeması ve kalıcı kayıt
// biçimi DEĞİŞMEZ, eski kayıtlar etiketsiz = argümansız okunur,
// resubmit metadata'yı kopyaladığı için argümanlar korunur.
//
// Desteklenen: i32 veya i64 parametreler (hepsi aynı tür), 0..=4 adet.
// f32/f64, bellek/pointer ve karışık imzalar v1'de desteklenmez.
// ============================================================

use std::collections::HashMap;

/// Görev etiketi anahtarı.
pub const ARGS_LABEL: &str = "wasm_args";
/// Üst sınır (typed imza kombinasyonlarıyla uyumlu).
pub const MAX_ARGS: usize = 4;

/// `"add(2,3)"` → `("add", [2,3])`. Parantez yoksa `(ad, [])`.
pub fn split_entrypoint(raw: &str) -> Result<(String, Vec<i64>), String> {
    let raw = raw.trim();
    let Some(open) = raw.find('(') else {
        return Ok((raw.to_string(), Vec::new()));
    };
    if !raw.ends_with(')') {
        return Err(format!("Geçersiz giriş noktası '{raw}': kapanış ')' yok"));
    }
    let name = raw[..open].trim();
    if name.is_empty() {
        return Err(format!("Geçersiz giriş noktası '{raw}': fonksiyon adı yok"));
    }
    let inner = &raw[open + 1..raw.len() - 1];
    let mut args = Vec::new();
    for part in inner.split(',') {
        let part = part.trim();
        if part.is_empty() {
            if inner.trim().is_empty() {
                break; // "run()" → argümansız
            }
            return Err(format!("Geçersiz giriş noktası '{raw}': boş argüman"));
        }
        let v: i64 = part
            .parse()
            .map_err(|_| format!("Geçersiz argüman '{part}': tamsayı bekleniyor"))?;
        args.push(v);
    }
    if args.len() > MAX_ARGS {
        return Err(format!(
            "En fazla {MAX_ARGS} argüman desteklenir, {} verildi",
            args.len()
        ));
    }
    Ok((name.to_string(), args))
}

/// Etikete yazılacak değer ("2,3"); boşsa etiket eklenmez.
pub fn encode_args(args: &[i64]) -> Option<String> {
    if args.is_empty() {
        None
    } else {
        Some(
            args.iter()
                .map(|a| a.to_string())
                .collect::<Vec<_>>()
                .join(","),
        )
    }
}

/// Görev etiketlerinden argümanları oku (bozuk/eksik → boş).
pub fn args_from_labels(labels: &HashMap<String, String>) -> Vec<i64> {
    labels
        .get(ARGS_LABEL)
        .map(|s| {
            s.split(',')
                .filter_map(|p| p.trim().parse::<i64>().ok())
                .take(MAX_ARGS)
                .collect()
        })
        .unwrap_or_default()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn plain_name_has_no_args() {
        assert_eq!(
            split_entrypoint("run").unwrap(),
            ("run".to_string(), vec![])
        );
        assert_eq!(
            split_entrypoint(" run() ").unwrap(),
            ("run".to_string(), vec![])
        );
    }

    #[test]
    fn call_syntax_parses_integers() {
        assert_eq!(
            split_entrypoint("add(2, 3)").unwrap(),
            ("add".to_string(), vec![2, 3])
        );
        assert_eq!(
            split_entrypoint("neg(-5)").unwrap(),
            ("neg".to_string(), vec![-5])
        );
    }

    #[test]
    fn rejects_bad_syntax() {
        assert!(split_entrypoint("add(2,3").is_err());
        assert!(split_entrypoint("(2,3)").is_err());
        assert!(split_entrypoint("add(2,,3)").is_err());
        assert!(split_entrypoint("add(x)").is_err());
        assert!(split_entrypoint("f(1,2,3,4,5)").is_err());
    }

    #[test]
    fn labels_round_trip() {
        let mut m = HashMap::new();
        assert!(args_from_labels(&m).is_empty());
        assert_eq!(encode_args(&[]), None);
        m.insert(ARGS_LABEL.to_string(), encode_args(&[2, -3]).unwrap());
        assert_eq!(args_from_labels(&m), vec![2, -3]);
    }
}
