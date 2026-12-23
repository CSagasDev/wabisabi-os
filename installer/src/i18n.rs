// Wabi installer · texts the user sees. Same criterion as the desktop:
// i18n/es.json is the base, the chosen language goes second, and a missing key falls back
// to Spanish (and then to the key itself). Spanish and English are embedded in the binary
// (the USB has no internet); any other language can be dropped as <code>.json in a folder.

use std::collections::HashMap;
use std::path::PathBuf;

const ES: &str = include_str!("../i18n/es.json");
const EN: &str = include_str!("../i18n/en.json");

pub struct I18n {
    base: HashMap<String, String>,
    current: HashMap<String, String>,
    code: String,
}

fn parse(json: &str) -> HashMap<String, String> {
    serde_json::from_str(json).unwrap_or_default()
}

/// Folders where extra languages are looked up: $WABI_I18N_DIR, then the installed one.
fn extra_dirs() -> Vec<PathBuf> {
    let mut v = Vec::new();
    if let Ok(d) = std::env::var("WABI_I18N_DIR") {
        v.push(PathBuf::from(d));
    }
    v.push(PathBuf::from("/usr/share/wabi/installer/i18n"));
    v
}

fn load(code: &str) -> Option<HashMap<String, String>> {
    match code {
        "es" => Some(parse(ES)),
        "en" => Some(parse(EN)),
        _ if code.chars().all(|c| c.is_ascii_alphanumeric() || c == '_' || c == '-') => extra_dirs()
            .into_iter()
            .find_map(|d| std::fs::read_to_string(d.join(format!("{code}.json"))).ok())
            .map(|s| parse(&s)),
        _ => None,
    }
}

impl I18n {
    pub fn new(code: &str) -> I18n {
        let mut i = I18n {
            base: parse(ES),
            current: HashMap::new(),
            code: "es".into(),
        };
        i.set_language(code);
        i
    }

    /// Changes the language on the spot. A language without a file keeps Spanish.
    pub fn set_language(&mut self, code: &str) {
        match load(code) {
            Some(map) => {
                self.current = map;
                self.code = code.to_string();
            }
            None => {
                self.current = HashMap::new();
                self.code = "es".into();
            }
        }
    }

    pub fn code(&self) -> &str {
        &self.code
    }

    pub fn t(&self, key: &str) -> String {
        self.current
            .get(key)
            .or_else(|| self.base.get(key))
            .cloned()
            .unwrap_or_else(|| key.to_string())
    }

    /// {0}, {1}... in the text are replaced by the arguments.
    pub fn tf<S: AsRef<str>>(&self, key: &str, args: &[S]) -> String {
        let mut s = self.t(key);
        for (i, a) in args.iter().enumerate() {
            s = s.replace(&format!("{{{i}}}"), a.as_ref());
        }
        s
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn english_has_the_same_keys_as_spanish() {
        let (es, en) = (parse(ES), parse(EN));
        assert!(!es.is_empty(), "es.json does not parse");
        let mut missing: Vec<_> = es.keys().filter(|k| !en.contains_key(*k)).collect();
        missing.extend(en.keys().filter(|k| !es.contains_key(*k)));
        assert!(missing.is_empty(), "keys not in both files: {missing:?}");
    }

    /// Every key written as t("...")/tf("...")/key: "..." in the code must exist in es.json.
    #[test]
    fn every_key_used_in_code_exists() {
        let es = parse(ES);
        let mut bad = Vec::new();
        for file in [
            "src/plan.rs",
            "src/tui.rs",
            "src/answers.rs",
            "src/disk.rs",
            "src/main.rs",
            "src/locale.rs",
        ] {
            let src = std::fs::read_to_string(file).unwrap_or_default();
            for part in src.split('"').skip(1).step_by(2) {
                let looks_like_key = part.contains('.')
                    && part
                        .chars()
                        .all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '.' || c == '_')
                    && part.split('.').all(|s| !s.is_empty())
                    && part.split('.').next().is_some_and(|p| KEY_PREFIXES.contains(&p));
                if looks_like_key && !es.contains_key(part) {
                    bad.push(format!("{file}: {part}"));
                }
            }
        }
        assert!(bad.is_empty(), "keys missing in es.json: {bad:#?}");
    }

    const KEY_PREFIXES: [&str; 17] = [
        "step", "ui", "lang", "kbd", "net", "disk", "user", "time", "hw", "sw", "sum", "plan", "val", "win", "err",
        "cli", "common",
    ];
}

#[cfg(test)]
mod dynamic_keys {
    use super::*;

    /// Keys the code builds at run time (step.N, disk.help.X, sw.X): they must exist too.
    #[test]
    fn dynamic_keys_exist() {
        let es = parse(ES);
        let mut keys: Vec<String> = Vec::new();
        for n in 1..=6 {
            keys.push(format!("step.{n}"));
            keys.push(format!("step.{n}.intro"));
        }
        for m in ["whole", "free", "shrink", "reinstall"] {
            keys.push(format!("disk.help.{m}"));
        }
        for b in ["brave", "firefox", "chrome"] {
            keys.push(format!("sw.{b}"));
        }
        for k in keys {
            assert!(es.contains_key(&k), "missing: {k}");
        }
    }
}
