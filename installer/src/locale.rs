// Wabi installer · friendly names for languages and keyboards (name + code).

use crate::system;

/// (language code, name in its own language)
const LANGUAGES: [(&str, &str); 30] = [
    ("es", "Español"),
    ("en", "English"),
    ("pt", "Português"),
    ("fr", "Français"),
    ("de", "Deutsch"),
    ("it", "Italiano"),
    ("ca", "Català"),
    ("gl", "Galego"),
    ("eu", "Euskara"),
    ("nl", "Nederlands"),
    ("ru", "Русский"),
    ("pl", "Polski"),
    ("uk", "Українська"),
    ("tr", "Türkçe"),
    ("sv", "Svenska"),
    ("da", "Dansk"),
    ("nb", "Norsk bokmål"),
    ("fi", "Suomi"),
    ("cs", "Čeština"),
    ("hu", "Magyar"),
    ("ro", "Română"),
    ("el", "Ελληνικά"),
    ("ja", "日本語"),
    ("ko", "한국어"),
    ("zh", "中文"),
    ("id", "Bahasa Indonesia"),
    ("vi", "Tiếng Việt"),
    ("th", "ไทย"),
    ("hi", "हिन्दी"),
    ("he", "עברית"),
];

#[derive(Debug, Clone)]
pub struct Entry {
    /// what is stored: es_GT.UTF-8 / la-latin1
    pub code: String,
    /// "Español — Guatemala" / "Español (Latinoamérica)"
    pub name: String,
}

impl Entry {
    /// "Name   code" as the lists show it
    pub fn line(&self) -> String {
        if self.name == self.code {
            self.code.clone()
        } else {
            format!("{}   {}", self.name, self.code)
        }
    }
}

pub fn language_name(code: &str) -> String {
    let lang = code.split(['_', '.']).next().unwrap_or(code);
    let base = LANGUAGES
        .iter()
        .find(|(c, _)| *c == lang)
        .map(|(_, n)| n.to_string())
        .unwrap_or_else(|| lang.to_string());
    match system::locale_territory(code) {
        Some(t) => format!("{base} — {t}"),
        None => base,
    }
}

/// glibc locales with their friendly names; Spanish and English first.
pub fn languages() -> Vec<Entry> {
    let mut v: Vec<Entry> = system::locales()
        .into_iter()
        .map(|c| Entry {
            name: language_name(&c),
            code: c,
        })
        .collect();
    v.sort_by_key(|e| {
        let l = e.code.split('_').next().unwrap_or("").to_string();
        let rank = match l.as_str() {
            "es" => 0,
            "en" => 1,
            _ => 2,
        };
        (rank, e.name.to_lowercase())
    });
    v
}

/// (console keymap, friendly name, X11 layout, variant)
const KEYBOARDS: [(&str, &str, &str, &str); 24] = [
    ("la-latin1", "Español (Latinoamérica)", "latam", ""),
    ("es", "Español (España)", "es", ""),
    ("us", "English (US)", "us", ""),
    ("us-acentos", "English (US, international)", "us", "intl"),
    ("uk", "English (UK)", "gb", ""),
    ("pt-latin9", "Português (Portugal)", "pt", ""),
    ("br-abnt2", "Português (Brasil)", "br", ""),
    ("fr", "Français (AZERTY)", "fr", ""),
    ("de-latin1", "Deutsch", "de", ""),
    ("it", "Italiano", "it", ""),
    ("nl", "Nederlands", "nl", ""),
    ("sv-latin1", "Svenska", "se", ""),
    ("dk-latin1", "Dansk", "dk", ""),
    ("no-latin1", "Norsk", "no", ""),
    ("fi", "Suomi", "fi", ""),
    ("pl2", "Polski", "pl", ""),
    ("cz", "Čeština", "cz", ""),
    ("ru", "Русский", "ru", ""),
    ("trq", "Türkçe", "tr", ""),
    ("jp106", "日本語", "jp", ""),
    ("dvorak", "English (Dvorak)", "us", "dvorak"),
    ("colemak", "English (Colemak)", "us", "colemak"),
    ("de", "Deutsch (sin latin1)", "de", ""),
    ("fr_CH", "Français (Suisse)", "ch", "fr"),
];

/// Console keymaps with friendly names: the known ones first (if the system has them), then the rest.
pub fn keyboards() -> Vec<Entry> {
    let system_maps = system::console_keymaps();
    let have = |c: &str| system_maps.is_empty() || system_maps.iter().any(|m| m == c);
    let mut v: Vec<Entry> = KEYBOARDS
        .iter()
        .filter(|(c, ..)| have(c))
        .map(|(c, n, ..)| Entry {
            code: c.to_string(),
            name: n.to_string(),
        })
        .collect();
    let mut rest: Vec<&String> = system_maps
        .iter()
        .filter(|m| !KEYBOARDS.iter().any(|(c, ..)| c == &m.as_str()))
        .collect();
    rest.sort();
    v.extend(rest.into_iter().map(|c| Entry {
        code: c.clone(),
        name: c.clone(),
    }));
    v
}

/// X11/Wayland layout and variant for a console keymap (la-latin1 -> latam).
pub fn xkb_for(keymap: &str) -> (String, String) {
    if let Some((_, _, l, v)) = KEYBOARDS.iter().find(|(c, ..)| *c == keymap) {
        return (l.to_string(), v.to_string());
    }
    let layouts = system::xkb_layouts();
    let prefix = keymap.split(['-', '_']).next().unwrap_or(keymap);
    for cand in [keymap, prefix] {
        if layouts.iter().any(|l| l == cand) {
            return (cand.to_string(), String::new());
        }
    }
    ("us".to_string(), String::new())
}

/// Console keymap that usually goes with a locale (es_GT -> la-latin1). Only a starting point.
pub fn default_keyboard_for(locale: &str) -> &'static str {
    let base = locale.split('.').next().unwrap_or("");
    let (lang, country) = base.split_once('_').unwrap_or((base, ""));
    match (lang, country) {
        ("es", "ES") => "es",
        ("es", _) => "la-latin1",
        ("en", "GB") => "uk",
        ("en", _) => "us",
        ("pt", "BR") => "br-abnt2",
        ("pt", _) => "pt-latin9",
        ("de", _) => "de-latin1",
        ("fr", _) => "fr",
        ("it", _) => "it",
        ("nl", _) => "nl",
        ("sv", _) => "sv-latin1",
        ("da", _) => "dk-latin1",
        ("nb" | "no", _) => "no-latin1",
        ("fi", _) => "fi",
        ("pl", _) => "pl2",
        ("cs", _) => "cz",
        ("ru", _) => "ru",
        ("tr", _) => "trq",
        ("ja", _) => "jp106",
        _ => "us",
    }
}
