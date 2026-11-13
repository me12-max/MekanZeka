//! Yerleşik, bağımlılıksız söz dizimi denetleyicisi ("Problems" kaynağı).
//!
//! Neden: telefonda rust-analyzer gibi dil sunucuları çalıştırılamaz; yine de
//! kullanıcı ve agent, en sık hataları (kapanmamış parantez, bozuk JSON)
//! sunucusuz görebilmeli. Bu bir derleyici DEĞİLDİR: yalnızca emin olduğu
//! şeyleri bildirir. Emin olamadığı durumda (ör. kapanmamış dize yüzünden
//! tarayıcı yolunu şaşırdıysa) parantez tanılarını SUSTURUR; yanlış alarm
//! vermektense hiç vermemek tercih edilir.
//!
//! * `json` → `serde_json` ile tam doğrulama (satır/sütunlu).
//! * Parantezli diller → `()[]{}` dengesi; dize/yorum/regex atlanarak.
//! * Python → aynı denge + kapanmamış üç tırnak.

use crate::models::{Diagnostic, DiagnosticSeverity, TextRange};

/// Bir dosya için bildirilecek en fazla tanı.
const MAX_DIAGNOSTICS: usize = 50;

const SOURCE: &str = "aether-lint";

#[derive(Clone, Copy)]
struct Syntax {
    /// Satır yorumu başlangıçları.
    line_comments: &'static [&'static str],
    /// Blok yorum (başlangıç, bitiş) ve iç içe geçebilir mi?
    block: Option<(&'static str, &'static str, bool)>,
    /// Tek satırlık dize tırnakları.
    quotes: &'static [char],
    /// `"""` / `'''` üçlü dizeler.
    triple: bool,
    /// Dizeler birden çok satıra yayılabilir mi (Rust)?
    multiline_strings: bool,
    /// JS/TS şablon dizeleri (`${}` iç içe).
    template: bool,
    /// Go ham dizeleri: `…` (kaçışsız, çok satırlı).
    raw_backtick: bool,
    /// Rust: `'a` ömrü / `'x'` karakter ayrımı ve `r#"…"#` ham dizeler.
    rust: bool,
    /// JS/TS: `/regex/` değişmezleri.
    regex: bool,
    /// Kapanmamış dize için uyarı verilsin mi? (JSX metnindeki `don't` yanlış alarm.)
    warn_unterminated: bool,
}

const BASE: Syntax = Syntax {
    line_comments: &["//"],
    block: Some(("/*", "*/", false)),
    quotes: &['"', '\''],
    triple: false,
    multiline_strings: false,
    template: false,
    raw_backtick: false,
    rust: false,
    regex: false,
    warn_unterminated: true,
};

fn syntax_for(ext: &str) -> Option<Syntax> {
    Some(match ext {
        "rs" => Syntax {
            block: Some(("/*", "*/", true)),
            quotes: &['"'],
            multiline_strings: true,
            rust: true,
            ..BASE
        },
        "js" | "mjs" | "cjs" | "ts" => Syntax {
            template: true,
            regex: true,
            ..BASE
        },
        "jsx" | "tsx" => Syntax {
            template: true,
            regex: true,
            warn_unterminated: false,
            ..BASE
        },
        "dart" => Syntax {
            block: Some(("/*", "*/", true)),
            triple: true,
            ..BASE
        },
        "java" | "kt" | "kts" | "cs" | "swift" | "c" | "h" | "cpp" | "cc" | "hpp" => Syntax {
            triple: matches!(ext, "kt" | "kts" | "swift" | "cs" | "java"),
            ..BASE
        },
        "go" => Syntax {
            raw_backtick: true,
            ..BASE
        },
        "css" => Syntax {
            line_comments: &[],
            ..BASE
        },
        "scss" => BASE,
        "py" => Syntax {
            line_comments: &["#"],
            block: None,
            triple: true,
            ..BASE
        },
        _ => return None,
    })
}

fn ext_of(path: &str) -> String {
    path.rsplit('/')
        .next()
        .and_then(|name| name.rsplit_once('.'))
        .map(|(_, e)| e.to_ascii_lowercase())
        .unwrap_or_default()
}

fn diag(
    path: &str,
    sev: DiagnosticSeverity,
    line: usize,
    col: usize,
    len: usize,
    code: &str,
    msg: String,
) -> Diagnostic {
    Diagnostic {
        path: path.to_string(),
        range: TextRange {
            start_line: line as u32,
            start_column: col as u32,
            end_line: line as u32,
            end_column: (col + len.max(1)) as u32,
        },
        severity: sev,
        code: Some(code.to_string()),
        source: Some(SOURCE.to_string()),
        message: msg,
    }
}

/// Dosya içeriğini denetler. Desteklenmeyen uzantıda boş döner.
pub fn check(path: &str, text: &str) -> Vec<Diagnostic> {
    let ext = ext_of(path);
    if ext == "json" {
        return check_json(path, text);
    }
    match syntax_for(&ext) {
        Some(syn) => scan_brackets(path, text, syn),
        None => Vec::new(),
    }
}

fn check_json(path: &str, text: &str) -> Vec<Diagnostic> {
    if text.trim().is_empty() {
        return Vec::new();
    }
    match serde_json::from_str::<serde_json::Value>(text) {
        Ok(_) => Vec::new(),
        Err(e) => {
            let line = e.line().saturating_sub(1);
            let col = e.column().saturating_sub(1);
            vec![diag(
                path,
                DiagnosticSeverity::Error,
                line,
                col,
                1,
                "json-syntax",
                format!("JSON hatası: {}", json_message_tr(&e.to_string())),
            )]
        }
    }
}

/// `serde_json` hata metnini Türkçeleştirir (konum bilgisi zaten satır/sütunda
/// verildiği için "at line X column Y" kuyruğu atılır). Bilinmeyen metin olduğu
/// gibi kalır.
fn json_message_tr(msg: &str) -> String {
    let base = match msg.rfind(" at line ") {
        Some(i) => &msg[..i],
        None => msg,
    };
    let tr = match base {
        "trailing comma" => "sondaki virgül geçersiz",
        "trailing characters" => "değerden sonra fazladan karakter var",
        "expected value" => "bir değer bekleniyordu",
        "expected `,` or `}`" => "`,` veya `}` bekleniyordu",
        "expected `,` or `]`" => "`,` veya `]` bekleniyordu",
        "expected `:`" => "`:` bekleniyordu",
        "key must be a string" => "anahtar çift tırnaklı metin olmalı",
        "expected ident" => "geçersiz sözcük (true/false/null bekleniyordu)",
        "invalid number" => "geçersiz sayı",
        "number out of range" => "sayı aralık dışı",
        "invalid escape" => "geçersiz kaçış dizisi",
        "EOF while parsing an object" => "nesne kapanmadan dosya bitti",
        "EOF while parsing a list" => "dizi kapanmadan dosya bitti",
        "EOF while parsing a string" => "metin kapanmadan dosya bitti",
        "EOF while parsing a value" => "değer tamamlanmadan dosya bitti",
        other if other.starts_with("control character") => {
            "metin içinde kaçışsız denetim karakteri var"
        }
        other => return other.to_string(),
    };
    tr.to_string()
}

#[derive(Clone, Copy)]
enum Frame {
    Bracket {
        ch: char,
        line: usize,
        col: usize,
    },
    /// JS/TS `${ … }` şablon ifadesi.
    TemplateExpr,
}

struct Scanner<'a> {
    chars: Vec<char>,
    i: usize,
    line: usize,
    col: usize,
    syn: Syntax,
    path: &'a str,
    out: Vec<Diagnostic>,
    stack: Vec<Frame>,
    /// Tarayıcı yolunu şaşırmış olabilir → parantez tanıları susturulur.
    uncertain: bool,
    /// İlk uyumsuzluktan sonra art arda alarm üretme.
    mismatch_reported: bool,
    prev_sig: Option<char>,
    prev_word: String,
}

fn closer_of(open: char) -> char {
    match open {
        '(' => ')',
        '[' => ']',
        _ => '}',
    }
}

impl<'a> Scanner<'a> {
    fn peek(&self, k: usize) -> Option<char> {
        self.chars.get(self.i + k).copied()
    }

    fn starts_with(&self, s: &str) -> bool {
        s.chars().enumerate().all(|(k, c)| self.peek(k) == Some(c))
    }

    fn advance(&mut self) {
        if let Some(c) = self.peek(0) {
            self.i += 1;
            if c == '\n' {
                self.line += 1;
                self.col = 0;
            } else {
                self.col += 1;
            }
        }
    }

    fn advance_n(&mut self, n: usize) {
        for _ in 0..n {
            self.advance();
        }
    }

    fn skip_line(&mut self) {
        while let Some(c) = self.peek(0) {
            if c == '\n' {
                break;
            }
            self.advance();
        }
    }

    /// Blok yorum; `i` başlangıç belirtecinde.
    fn skip_block(&mut self, open: &str, close: &str, nested: bool) {
        self.advance_n(open.chars().count());
        let mut depth = 1usize;
        while self.peek(0).is_some() {
            if nested && self.starts_with(open) {
                depth += 1;
                self.advance_n(open.chars().count());
            } else if self.starts_with(close) {
                depth -= 1;
                self.advance_n(close.chars().count());
                if depth == 0 {
                    return;
                }
            } else {
                self.advance();
            }
        }
        self.uncertain = true;
        if self.syn.warn_unterminated {
            self.warn("Kapanmamış blok yorum", open.chars().count());
        }
    }

    fn warn(&mut self, msg: &str, len: usize) {
        if self.out.len() < MAX_DIAGNOSTICS {
            self.out.push(diag(
                self.path,
                DiagnosticSeverity::Warning,
                self.line,
                self.col,
                len,
                "unterminated",
                msg.to_string(),
            ));
        }
    }

    /// Tek satırlık / çok satırlık dize. `i` açılış tırnağında.
    fn skip_string(&mut self, q: char) {
        let (sl, sc) = (self.line, self.col);
        if self.syn.triple && self.peek(1) == Some(q) && self.peek(2) == Some(q) {
            self.advance_n(3);
            while self.peek(0).is_some() {
                if self.peek(0) == Some('\\') {
                    self.advance_n(2);
                } else if self.peek(0) == Some(q)
                    && self.peek(1) == Some(q)
                    && self.peek(2) == Some(q)
                {
                    self.advance_n(3);
                    return;
                } else {
                    self.advance();
                }
            }
            self.unterminated(sl, sc, 3);
            return;
        }
        self.advance(); // açılış
        loop {
            match self.peek(0) {
                None => {
                    self.unterminated(sl, sc, 1);
                    return;
                }
                Some('\\') => self.advance_n(2),
                Some(c) if c == q => {
                    self.advance();
                    return;
                }
                Some('\n') if !self.syn.multiline_strings => {
                    // Satır sonunda kapanmadı: devam et ama emin değiliz.
                    self.unterminated(sl, sc, 1);
                    return;
                }
                Some(_) => self.advance(),
            }
        }
    }

    fn unterminated(&mut self, line: usize, col: usize, len: usize) {
        self.uncertain = true;
        if self.syn.warn_unterminated && self.out.len() < MAX_DIAGNOSTICS {
            self.out.push(diag(
                self.path,
                DiagnosticSeverity::Warning,
                line,
                col,
                len,
                "unterminated",
                "Kapanmamış dize".to_string(),
            ));
        }
    }

    /// Rust: `'` ya ömür (`'a`) ya karakter (`'x'`, `'\n'`, `'{'`).
    fn rust_quote(&mut self) {
        if self.peek(1) == Some('\\') {
            // '\n', '\'' , '\u{..}' — kapanış tırnağına kadar (en çok 12 karakter).
            self.advance_n(2);
            for _ in 0..12 {
                match self.peek(0) {
                    Some('\'') => {
                        self.advance();
                        return;
                    }
                    Some('\n') | None => return,
                    _ => self.advance(),
                }
            }
        } else if self.peek(2) == Some('\'') {
            self.advance_n(3);
        } else {
            self.advance(); // ömür işareti
        }
    }

    /// Rust ham dize: `r"…"`, `r#"…"#`, `br#"…"#`. Eşleşirse tüketir.
    fn try_rust_raw(&mut self) -> bool {
        let mut k = 0;
        if self.peek(k) == Some('b') {
            k += 1;
        }
        if self.peek(k) != Some('r') {
            return false;
        }
        k += 1;
        let mut hashes = 0;
        while self.peek(k) == Some('#') {
            hashes += 1;
            k += 1;
        }
        if self.peek(k) != Some('"') {
            return false;
        }
        let (sl, sc) = (self.line, self.col);
        self.advance_n(k + 1);
        loop {
            match self.peek(0) {
                None => {
                    self.unterminated(sl, sc, 1);
                    return true;
                }
                Some('"') if (0..hashes).all(|h| self.peek(1 + h) == Some('#')) => {
                    self.advance_n(1 + hashes);
                    return true;
                }
                Some(_) => self.advance(),
            }
        }
    }

    fn skip_go_raw(&mut self) {
        let (sl, sc) = (self.line, self.col);
        self.advance();
        while let Some(c) = self.peek(0) {
            self.advance();
            if c == '`' {
                return;
            }
        }
        self.unterminated(sl, sc, 1);
    }

    /// JS/TS şablon dizesinin gövdesi; `i` açılış ``` ` ``` ya da `}`den SONRA.
    /// `${` görürse çerçeve ekleyip kod moduna döner.
    fn scan_template_body(&mut self) {
        let (sl, sc) = (self.line, self.col);
        loop {
            match self.peek(0) {
                None => {
                    self.unterminated(sl, sc, 1);
                    return;
                }
                Some('\\') => self.advance_n(2),
                Some('`') => {
                    self.advance();
                    return;
                }
                Some('$') if self.peek(1) == Some('{') => {
                    self.advance_n(2);
                    self.stack.push(Frame::TemplateExpr);
                    return;
                }
                Some(_) => self.advance(),
            }
        }
    }

    /// JS/TS: `/` bir regex mi (bölme değil mi)?
    fn slash_starts_regex(&self) -> bool {
        match self.prev_sig {
            None => true,
            Some(c) if "(,=:[!&|?{};+-*%<>~^".contains(c) => true,
            Some(c) if c.is_alphanumeric() || c == '_' || c == '$' => matches!(
                self.prev_word.as_str(),
                "return"
                    | "typeof"
                    | "case"
                    | "of"
                    | "in"
                    | "yield"
                    | "await"
                    | "delete"
                    | "void"
                    | "throw"
                    | "new"
                    | "else"
                    | "do"
            ),
            _ => false,
        }
    }

    fn skip_regex(&mut self) -> bool {
        // Önce bu satırda kapanış var mı bak (yoksa bölme say).
        let mut k = 1;
        let mut in_class = false;
        loop {
            match self.peek(k) {
                None | Some('\n') => return false,
                Some('\\') => k += 2,
                Some('[') => {
                    in_class = true;
                    k += 1;
                }
                Some(']') => {
                    in_class = false;
                    k += 1;
                }
                Some('/') if !in_class => break,
                Some(_) => k += 1,
            }
        }
        self.advance_n(k + 1);
        true
    }

    fn open(&mut self, ch: char) {
        self.stack.push(Frame::Bracket {
            ch,
            line: self.line,
            col: self.col,
        });
        self.advance();
    }

    fn close(&mut self, ch: char) {
        match self.stack.last().copied() {
            Some(Frame::Bracket { ch: o, .. }) if closer_of(o) == ch => {
                self.stack.pop();
            }
            Some(Frame::TemplateExpr) if ch == '}' => {
                self.stack.pop();
                self.advance();
                self.scan_template_body();
                return;
            }
            Some(Frame::Bracket { ch: o, line, col }) => {
                if !self.mismatch_reported && self.out.len() < MAX_DIAGNOSTICS {
                    self.mismatch_reported = true;
                    let msg = format!(
                        "'{ch}' beklenmiyor: satır {} sütun {} içindeki '{o}' önce kapatılmalı",
                        line + 1,
                        col + 1
                    );
                    self.out.push(diag(
                        self.path,
                        DiagnosticSeverity::Error,
                        self.line,
                        self.col,
                        1,
                        "bracket-mismatch",
                        msg,
                    ));
                }
            }
            _ => {
                if !self.mismatch_reported && self.out.len() < MAX_DIAGNOSTICS {
                    self.mismatch_reported = true;
                    self.out.push(diag(
                        self.path,
                        DiagnosticSeverity::Error,
                        self.line,
                        self.col,
                        1,
                        "bracket-unexpected",
                        format!("Beklenmeyen '{ch}': eşleşen açılış yok"),
                    ));
                }
            }
        }
        self.advance();
    }

    fn run(&mut self) {
        while let Some(c) = self.peek(0) {
            // Yorumlar
            let mut handled = false;
            for lc in self.syn.line_comments {
                if self.starts_with(lc) {
                    self.skip_line();
                    handled = true;
                    break;
                }
            }
            if handled {
                continue;
            }
            if let Some((o, cl, nested)) = self.syn.block {
                if self.starts_with(o) {
                    self.skip_block(o, cl, nested);
                    continue;
                }
            }
            // Dizeler
            if self.syn.rust
                && (c == 'r' || c == 'b')
                && self.prev_sig_is_boundary()
                && self.try_rust_raw()
            {
                self.prev_sig = Some('"');
                self.prev_word.clear();
                continue;
            }
            if self.syn.rust && c == '\'' {
                self.rust_quote();
                self.prev_sig = Some('\'');
                self.prev_word.clear();
                continue;
            }
            if self.syn.quotes.contains(&c) {
                self.skip_string(c);
                self.prev_sig = Some('"');
                self.prev_word.clear();
                continue;
            }
            if self.syn.template && c == '`' {
                self.advance();
                self.scan_template_body();
                self.prev_sig = Some('"');
                self.prev_word.clear();
                continue;
            }
            if self.syn.raw_backtick && c == '`' {
                self.skip_go_raw();
                self.prev_sig = Some('"');
                self.prev_word.clear();
                continue;
            }
            if self.syn.regex && c == '/' && self.slash_starts_regex() && self.skip_regex() {
                self.prev_sig = Some('"');
                self.prev_word.clear();
                continue;
            }
            // Parantezler
            match c {
                '(' | '[' | '{' => {
                    self.open(c);
                    self.prev_sig = Some(c);
                    self.prev_word.clear();
                }
                ')' | ']' | '}' => {
                    self.close(c);
                    self.prev_sig = Some(c);
                    self.prev_word.clear();
                }
                c if c.is_whitespace() => self.advance(),
                c => {
                    if c.is_alphanumeric() || c == '_' || c == '$' {
                        if !self
                            .prev_sig
                            .is_some_and(|p| p.is_alphanumeric() || p == '_' || p == '$')
                        {
                            self.prev_word.clear();
                        }
                        self.prev_word.push(c);
                    } else {
                        self.prev_word.clear();
                    }
                    self.prev_sig = Some(c);
                    self.advance();
                }
            }
        }
    }

    /// `r"…"` bir tanımlayıcının ortası olmasın (`bar"` değil).
    fn prev_sig_is_boundary(&self) -> bool {
        !self
            .prev_sig
            .is_some_and(|p| p.is_alphanumeric() || p == '_')
    }
}

fn scan_brackets(path: &str, text: &str, syn: Syntax) -> Vec<Diagnostic> {
    let mut s = Scanner {
        chars: text.chars().collect(),
        i: 0,
        line: 0,
        col: 0,
        syn,
        path,
        out: Vec::new(),
        stack: Vec::new(),
        uncertain: false,
        mismatch_reported: false,
        prev_sig: None,
        prev_word: String::new(),
    };
    s.run();

    // Emin değilsek parantez tanılarını sustur; yalnızca "kapanmamış dize" kalır.
    if s.uncertain {
        s.out.retain(|d| d.code.as_deref() == Some("unterminated"));
        return s.out;
    }
    if !s.mismatch_reported {
        for f in s.stack.iter() {
            if let Frame::Bracket { ch, line, col } = *f {
                if s.out.len() >= MAX_DIAGNOSTICS {
                    break;
                }
                s.out.push(diag(
                    path,
                    DiagnosticSeverity::Error,
                    line,
                    col,
                    1,
                    "bracket-unclosed",
                    format!("'{ch}' açılmış ama kapanmamış"),
                ));
            }
        }
    }
    s.out
}

#[cfg(test)]
mod tests {
    use super::*;

    fn msgs(path: &str, text: &str) -> Vec<String> {
        check(path, text).into_iter().map(|d| d.message).collect()
    }

    fn codes(path: &str, text: &str) -> Vec<String> {
        check(path, text)
            .into_iter()
            .filter_map(|d| d.code)
            .collect()
    }

    #[test]
    fn balanced_rust_is_clean() {
        let src = r##"
fn main() {
    let s = "a { b ( c";
    let c = '{';
    let l: &'static str = "x";
    // yorum ( [ {
    /* blok { /* iç ( */ } */
    let raw = r#"{ ( [ "quoted" "#;
    foo(vec![1, 2, 3], |x| { x + 1 });
}
"##;
        assert!(check("a.rs", src).is_empty(), "{:?}", msgs("a.rs", src));
    }

    #[test]
    fn unclosed_brace_points_at_opener() {
        let d = check("a.rs", "fn main() {\n    let x = 1;\n");
        assert_eq!(d.len(), 1);
        assert_eq!(d[0].code.as_deref(), Some("bracket-unclosed"));
        assert_eq!(d[0].range.start_line, 0);
        assert_eq!(d[0].range.start_column, 10);
    }

    #[test]
    fn unexpected_closer() {
        assert_eq!(
            codes("a.js", "const a = 1;\n}\n"),
            vec!["bracket-unexpected"]
        );
    }

    #[test]
    fn mismatch_reported_once_without_cascade() {
        let d = check("a.dart", "void f() { foo(1, 2]; bar(} \n");
        assert_eq!(
            d.len(),
            1,
            "{:?}",
            d.iter().map(|x| &x.message).collect::<Vec<_>>()
        );
        assert_eq!(d[0].code.as_deref(), Some("bracket-mismatch"));
    }

    #[test]
    fn js_templates_regex_and_division() {
        let src = "const t = `a ${ x({k: 1}) } b ${ `n ${y}` }`;\n\
                   const r = /[/'\"(]/g.test(s);\n\
                   const d = (a + b) / 2 / (c);\n";
        assert!(check("a.ts", src).is_empty(), "{:?}", msgs("a.ts", src));
    }

    #[test]
    fn jsx_apostrophe_text_is_silent() {
        let src = "const a = <p>don't ( worry</p>;\n";
        // Emin değiliz → tanı yok (yanlış alarm yok).
        assert!(check("a.jsx", src).is_empty());
    }

    #[test]
    fn unterminated_string_warns_and_silences_brackets() {
        let d = check("a.dart", "var s = 'abc;\nvoid f( {\n");
        assert_eq!(d.len(), 1);
        assert_eq!(d[0].code.as_deref(), Some("unterminated"));
    }

    #[test]
    fn python_triple_quotes_and_comments() {
        let src = "def f(a, b):\n    '''doc ( ['''\n    return [a, b]  # ( yorum\n";
        assert!(check("a.py", src).is_empty(), "{:?}", msgs("a.py", src));
        assert_eq!(codes("a.py", "x = (1,\n"), vec!["bracket-unclosed"]);
    }

    #[test]
    fn go_raw_strings_and_css() {
        assert!(check("a.go", "var s = `{ ( [`\nfunc f() {}\n").is_empty());
        assert!(check("a.css", "a { color: red; } /* { */\n").is_empty());
    }

    #[test]
    fn json_errors_have_positions() {
        let d = check("a.json", "{\"a\": 1,}");
        assert_eq!(d.len(), 1);
        assert_eq!(d[0].range.start_line, 0);
        assert!(d[0].message.starts_with("JSON hatası"));
        assert!(d[0].message.contains("sondaki virgül"), "{}", d[0].message);
        assert_eq!(
            json_message_tr("EOF while parsing an object at line 1 column 5"),
            "nesne kapanmadan dosya bitti"
        );
        assert_eq!(
            json_message_tr("bilinmeyen at line 2 column 1"),
            "bilinmeyen"
        );
        assert!(check("a.json", "").is_empty());
        assert!(check("a.json", "{\"a\": [1, 2]}").is_empty());
    }

    #[test]
    fn unknown_extension_and_no_extension_are_ignored() {
        assert!(check("README", "{{{").is_empty());
        assert!(check("a.txt", "((((").is_empty());
        assert!(check("dir.v2/file", "((((").is_empty());
    }

    #[test]
    fn diagnostics_are_capped() {
        let src = "(".repeat(500);
        assert!(check("a.rs", &src).len() <= MAX_DIAGNOSTICS);
    }

    #[test]
    fn crlf_and_unicode_columns() {
        let d = check("a.rs", "let ü = (\r\n");
        assert_eq!(d.len(), 1);
        assert_eq!(d[0].range.start_line, 0);
        assert_eq!(d[0].range.start_column, 8);
    }
}
