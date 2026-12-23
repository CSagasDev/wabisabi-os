// Wabi Text · host of the shared theme (module Wabi) in an app (the same file as apps/wabifiles/src/theme.rs, apps/wabiview): it hands QML the texts of the three theme files and a
// stamp that changes when one of them changes; QML asks for the stamp every second and, if it changed, calls
// Theme.applyTexts(). Same files and order as the desktop: factory → colors (matugen) → the user's theme.json.
#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    extern "RustQt" {
        #[qobject]
        #[qml_element]
        type ThemeFiles = super::ThemeFilesRust;

        /// {"defaults", "colors", "user", "styles", "palettes"}: the texts of the theme files ("" for one that is not there)
        #[qinvokable]
        fn texts(self: &ThemeFiles) -> QString;

        /// changes when any of the three files changes (their modification times)
        #[qinvokable]
        fn stamp(self: &ThemeFiles) -> QString;

        /// the texts in Wabi's language: i18n/es.json (the base) with i18n/<language>.json of wabi.conf on top
        #[qinvokable]
        fn strings(self: &ThemeFiles) -> QString;
    }
}

use cxx_qt_lib::QString;
use std::path::PathBuf;

#[derive(Default)]
pub struct ThemeFilesRust;

/// the project (or, installed, /usr/share/wabi): WABI_ROOT if set, else where this app was built from
pub fn root() -> PathBuf {
    if let Some(r) = std::env::var_os("WABI_ROOT") {
        return PathBuf::from(r);
    }
    let installed = PathBuf::from("/usr/share/wabisabi-shell");
    if installed.join("theme/defaults.json").is_file() && !PathBuf::from(concat!(env!("CARGO_MANIFEST_DIR"), "/../../theme")).is_dir() {
        return installed;
    }
    PathBuf::from(concat!(env!("CARGO_MANIFEST_DIR"), "/../.."))
}

/// Wabi's own folder: WABI_CONFIG, or $XDG_CONFIG_HOME/wabi, or ~/.config/wabi (the same rule as scripts/wabi-common)
fn wabi_dir() -> PathBuf {
    std::env::var_os("WABI_CONFIG").map(PathBuf::from).unwrap_or_else(|| {
        std::env::var_os("XDG_CONFIG_HOME")
            .map(PathBuf::from)
            .unwrap_or_else(|| PathBuf::from(std::env::var("HOME").unwrap_or_default()).join(".config"))
            .join("wabi")
    })
}

/// the wallpaper's colors: what matugen generated (WABI_STATE), or the factory's until there are any
fn generated_colors() -> PathBuf {
    let state = std::env::var_os("WABI_STATE").map(PathBuf::from).unwrap_or_else(|| {
        std::env::var_os("XDG_STATE_HOME")
            .map(PathBuf::from)
            .unwrap_or_else(|| PathBuf::from(std::env::var("HOME").unwrap_or_default()).join(".local/state"))
            .join("wabi")
    });
    let colors = state.join("colors/colors.scss");
    if colors.is_file() { colors } else { root().join("config/quickshell/colors.scss") }
}

fn files() -> [PathBuf; 5] {
    let wabi = wabi_dir();
    [
        root().join("theme/defaults.json"),
        generated_colors(),
        wabi.join("theme.json"),
        root().join("theme/styles.json"),
        root().join("theme/palettes.json"),
    ]
}

impl qobject::ThemeFiles {
    fn texts(&self) -> QString {
        let [defaults, colors, user, styles, palettes] = files().map(|p| std::fs::read_to_string(p).unwrap_or_default());
        let json = serde_json::json!({ "defaults": defaults, "colors": colors, "user": user, "styles": styles, "palettes": palettes });
        QString::from(json.to_string().as_str())
    }

    fn strings(&self) -> QString {
        let read = |lang: &str| -> serde_json::Map<String, serde_json::Value> {
            std::fs::read_to_string(root().join(format!("i18n/{lang}.json")))
                .ok()
                .and_then(|t| serde_json::from_str(&t).ok())
                .unwrap_or_default()
        };
        let conf = std::fs::read_to_string(wabi_dir().join("wabi.conf")).unwrap_or_default();
        let lang = conf.lines().find_map(|l| l.strip_prefix("language=")).map(|v| v.trim().to_string()).unwrap_or_else(|| "es".into());
        let mut texts = read("es");
        if lang != "es" {
            texts.extend(read(&lang));
        }
        QString::from(serde_json::Value::Object(texts).to_string().as_str())
    }

    fn stamp(&self) -> QString {
        let stamp: Vec<String> = files()
            .iter()
            .map(|p| match std::fs::metadata(p).and_then(|m| m.modified()) {
                Ok(t) => format!("{:?}", t),
                Err(_) => "-".into(),
            })
            .collect();
        QString::from(stamp.join("|").as_str())
    }
}
