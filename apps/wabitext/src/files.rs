// Wabi Text · the Rust side: reading and writing a text file (UTF-8; Windows line ends kept as they were), and what
// is around it (its date, to notice a change from outside; a new window).
#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    extern "RustQt" {
        #[qobject]
        #[qml_element]
        type Files = super::FilesRust;

        /// a file: {ok, text, crlf, stamp, warning} or {ok: false, error: notfound|denied|binary|big|…}
        #[qinvokable]
        fn read(self: &Files, path: &QString) -> QString;

        /// writes it whole at once (a half-written file is never left); "" or the error
        #[qinvokable]
        fn write(self: &Files, path: &QString, text: &QString, crlf: bool) -> QString;

        /// its date: changes when someone else writes it
        #[qinvokable]
        fn stamp(self: &Files, path: &QString) -> QString;

        /// "~/notas.txt", "notas.txt" (next to `base`) → a full path
        #[qinvokable]
        fn expand(self: &Files, path: &QString, base: &QString) -> QString;

        /// the user's home folder (shown as ~)
        #[qinvokable]
        #[cxx_name = "homeDir"]
        fn home_dir(self: &Files) -> QString;

        /// the user's Documents folder (where an untitled one is saved)
        #[qinvokable]
        fn documents(self: &Files) -> QString;

        /// another window of this editor, with that file (or empty)
        #[qinvokable]
        #[cxx_name = "newWindow"]
        fn new_window(self: &Files, path: &QString);
    }
}

use cxx_qt_lib::QString;
use serde_json::json;
use std::fs;
use std::io;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::UNIX_EPOCH;

#[derive(Default)]
pub struct FilesRust;

const BIG: u64 = 8 * 1024 * 1024;

fn q(s: &str) -> QString {
    QString::from(s)
}

fn why(e: &io::Error) -> String {
    match e.kind() {
        io::ErrorKind::NotFound => "notfound".into(),
        io::ErrorKind::PermissionDenied => "denied".into(),
        _ => e.to_string(),
    }
}

fn stamp_of(p: &Path) -> String {
    fs::metadata(p)
        .and_then(|m| m.modified())
        .ok()
        .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
        .map(|d| d.as_nanos().to_string())
        .unwrap_or_default()
}

fn home() -> PathBuf {
    PathBuf::from(std::env::var("HOME").unwrap_or_default())
}

impl qobject::Files {
    fn read(&self, path: &QString) -> QString {
        let p = PathBuf::from(path.to_string());
        let size = match fs::metadata(&p) {
            Ok(m) => m.len(),
            Err(e) => return q(&json!({ "ok": false, "error": why(&e) }).to_string()),
        };
        if size > BIG {
            return q(&json!({ "ok": false, "error": "big" }).to_string());
        }
        let bytes = match fs::read(&p) {
            Ok(b) => b,
            Err(e) => return q(&json!({ "ok": false, "error": why(&e) }).to_string()),
        };
        if bytes.contains(&0) {
            return q(&json!({ "ok": false, "error": "binary" }).to_string());
        }
        let (text, warning) = match String::from_utf8(bytes) {
            Ok(t) => (t, ""),
            Err(e) => (String::from_utf8_lossy(e.as_bytes()).into_owned(), "encoding"),
        };
        let crlf = text.contains("\r\n");
        let text = if crlf { text.replace("\r\n", "\n") } else { text };
        q(&json!({ "ok": true, "text": text, "crlf": crlf, "stamp": stamp_of(&p), "warning": warning }).to_string())
    }

    fn write(&self, path: &QString, text: &QString, crlf: bool) -> QString {
        let p = PathBuf::from(path.to_string());
        let mut text = text.to_string();
        if crlf {
            text = text.replace('\n', "\r\n");
        }
        let tmp = p.with_file_name(format!(".{}.wabitext", p.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default()));
        let r = fs::write(&tmp, text.as_bytes()).and_then(|_| {
            // keep the file's permissions (a script stays executable)
            if let Ok(m) = fs::metadata(&p) {
                let _ = fs::set_permissions(&tmp, m.permissions());
            }
            fs::rename(&tmp, &p)
        });
        if r.is_err() {
            let _ = fs::remove_file(&tmp);
        }
        q(&r.err().map(|e| why(&e)).unwrap_or_default())
    }

    fn stamp(&self, path: &QString) -> QString {
        q(&stamp_of(Path::new(&path.to_string())))
    }

    fn expand(&self, path: &QString, base: &QString) -> QString {
        let s = path.to_string();
        let s = s.trim();
        let p = if s == "~" {
            home()
        } else if let Some(rest) = s.strip_prefix("~/") {
            home().join(rest)
        } else if s.starts_with('/') {
            PathBuf::from(s)
        } else {
            PathBuf::from(base.to_string()).join(s)
        };
        q(&p.to_string_lossy())
    }

    fn home_dir(&self) -> QString {
        q(&home().to_string_lossy())
    }

    fn documents(&self) -> QString {
        let h = home();
        let text = fs::read_to_string(h.join(".config/user-dirs.dirs")).unwrap_or_default();
        let p = text
            .lines()
            .find_map(|l| l.strip_prefix("XDG_DOCUMENTS_DIR="))
            .map(|v| PathBuf::from(v.trim_matches('"').replace("$HOME", &h.to_string_lossy())))
            .filter(|p| p.is_dir())
            .unwrap_or(h);
        q(&p.to_string_lossy())
    }

    fn new_window(&self, path: &QString) {
        if let Ok(me) = std::env::current_exe() {
            let mut c = Command::new("setsid");
            c.arg("-f").arg(me).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null());
            let p = path.to_string();
            if !p.is_empty() {
                c.arg(p);
            }
            let _ = c.status();
        }
    }
}
