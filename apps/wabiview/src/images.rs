// Wabi View · the Rust side: the pictures of a folder, their details, and what is done with them (the trash, the
// clipboard, saving an edited one as JPEG with good quality). Handed to QML as JSON.
#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    extern "RustQt" {
        #[qobject]
        #[qml_element]
        type Images = super::ImagesRust;

        /// the pictures of the folder of a file (or of a folder): {folder, files: [{name, path, size, mtime}], start}
        #[qinvokable]
        fn open(self: &Images, path: &QString) -> QString;

        /// a picture's size and date: {size, mtime}
        #[qinvokable]
        fn info(self: &Images, path: &QString) -> QString;

        /// to the trash; "" or what went wrong
        #[qinvokable]
        fn trash(self: &Images, path: &QString) -> QString;

        /// a picture to the clipboard (as PNG)
        #[qinvokable]
        #[cxx_name = "copyImage"]
        fn copy_image(self: &Images, path: &QString);

        /// a temporary PNG where QML saves what it draws (the edited picture) before it goes somewhere
        #[qinvokable]
        #[cxx_name = "tempFile"]
        fn temp_file(self: &Images) -> QString;

        /// where a copy goes: "foto (editada).jpg", "foto (editada 2).jpg"…
        #[qinvokable]
        #[cxx_name = "copyName"]
        fn copy_name(self: &Images, path: &QString, word: &QString) -> QString;

        /// the PNG QML drew (the picture with its marks, at full size) → the target, with the edits that change its
        /// shape: ops = {"crop": [x, y, w, h] | null, "rotate": 0|90|180|270, "flip": bool}. JPEG with good quality.
        /// "" or the error
        #[qinvokable]
        fn store(self: &Images, png: &QString, target: &QString, ops: &QString) -> QString;

        /// the user's pictures folder (to open when nothing was given)
        #[qinvokable]
        fn pictures(self: &Images) -> QString;
    }
}

use cxx_qt_lib::QString;
use serde_json::{json, Value};
use std::fs;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::UNIX_EPOCH;

#[derive(Default)]
pub struct ImagesRust;

const PICTURES: [&str; 13] = ["png", "jpg", "jpeg", "gif", "webp", "bmp", "svg", "avif", "jxl", "tif", "tiff", "ico", "heic"];

fn q(s: &str) -> QString {
    QString::from(s)
}

fn is_picture(p: &Path) -> bool {
    p.extension().map(|e| PICTURES.contains(&e.to_string_lossy().to_lowercase().as_str())).unwrap_or(false)
}

fn details(p: &Path) -> Value {
    let m = fs::metadata(p).ok();
    json!({
        "size": m.as_ref().map(|m| m.len()).unwrap_or(0),
        "mtime": m.and_then(|m| m.modified().ok()).and_then(|t| t.duration_since(UNIX_EPOCH).ok()).map(|d| d.as_secs()).unwrap_or(0),
    })
}

impl qobject::Images {
    fn open(&self, path: &QString) -> QString {
        let path = PathBuf::from(path.to_string().trim_start_matches("file://"));
        let (folder, start) = if path.is_dir() { (path.clone(), None) } else { (path.parent().map(Path::to_path_buf).unwrap_or_default(), Some(path.clone())) };
        let files: Vec<Value> = fs::read_dir(&folder)
            .map(|r| {
                r.filter_map(|e| e.ok())
                    .map(|e| e.path())
                    .filter(|p| p.is_file() && is_picture(p))
                    .map(|p| {
                        let mut d = details(&p);
                        d["name"] = json!(p.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default());
                        d["path"] = json!(p.to_string_lossy());
                        d
                    })
                    .collect()
            })
            .unwrap_or_default();
        q(&json!({ "folder": folder.to_string_lossy(), "files": files, "start": start.map(|s| s.to_string_lossy().into_owned()) }).to_string())
    }

    fn info(&self, path: &QString) -> QString {
        q(&details(Path::new(&path.to_string())).to_string())
    }

    fn trash(&self, path: &QString) -> QString {
        match Command::new("gio").args(["trash", "--", &path.to_string()]).output() {
            Ok(o) if o.status.success() => q(""),
            Ok(o) => q(String::from_utf8_lossy(&o.stderr).trim()),
            Err(e) => q(&e.to_string()),
        }
    }

    fn copy_image(&self, path: &QString) {
        if let Ok(file) = fs::File::open(path.to_string()) {
            if let Ok(mut child) = Command::new("wl-copy").args(["--type", "image/png"]).stdin(Stdio::from(file)).spawn() {
                std::thread::spawn(move || { let _ = child.wait(); });
            }
        }
    }

    fn temp_file(&self) -> QString {
        let dir = std::env::var("XDG_RUNTIME_DIR").map(PathBuf::from).unwrap_or_else(|_| std::env::temp_dir()).join("wabiview");
        let _ = fs::create_dir_all(&dir);
        q(&dir.join(format!("edit-{}.png", std::process::id())).to_string_lossy())
    }

    fn copy_name(&self, path: &QString, word: &QString) -> QString {
        let p = PathBuf::from(path.to_string());
        let dir = p.parent().map(Path::to_path_buf).unwrap_or_default();
        let stem = p.file_stem().map(|s| s.to_string_lossy().into_owned()).unwrap_or_default();
        let ext = p.extension().map(|e| format!(".{}", e.to_string_lossy())).unwrap_or_default();
        let word = word.to_string();
        let candidate = |n: u32| dir.join(if n == 1 { format!("{stem} ({word}){ext}") } else { format!("{stem} ({word} {n}){ext}") });
        let found = (1..).map(candidate).find(|c| !c.exists()).unwrap();
        q(&found.to_string_lossy())
    }

    fn store(&self, png: &QString, target: &QString, ops: &QString) -> QString {
        let (png, target) = (png.to_string(), target.to_string());
        let ops: Value = serde_json::from_str(&ops.to_string()).unwrap_or(Value::Null);
        // crop first (it is in the picture's own pixels), then mirror and turn, as they were seen
        let mut args: Vec<String> = vec![png.clone()];
        if let Some(c) = ops["crop"].as_array().filter(|c| c.len() == 4) {
            let n: Vec<i64> = c.iter().map(|v| v.as_f64().unwrap_or(0.0).round() as i64).collect();
            args.extend(["-crop".into(), format!("{}x{}+{}+{}", n[2].max(1), n[3].max(1), n[0].max(0), n[1].max(0)), "+repage".into()]);
        }
        if ops["flip"].as_bool().unwrap_or(false) {
            args.push("-flop".into());
        }
        let turn = ops["rotate"].as_i64().unwrap_or(0).rem_euclid(360);
        if turn != 0 {
            args.extend(["-rotate".into(), turn.to_string()]);
        }
        args.extend(["-quality".into(), "92".into(), target.clone()]);
        let r = Command::new("magick")
            .args(&args)
            .status()
            .map_err(|e| e.to_string())
            .and_then(|s| if s.success() { Ok(()) } else { Err("magick".into()) });
        let _ = fs::remove_file(&png);
        q(&r.err().unwrap_or_default())
    }

    fn pictures(&self) -> QString {
        let home = PathBuf::from(std::env::var("HOME").unwrap_or_default());
        let text = fs::read_to_string(home.join(".config/user-dirs.dirs")).unwrap_or_default();
        let p = text
            .lines()
            .find_map(|l| l.strip_prefix("XDG_PICTURES_DIR="))
            .map(|v| PathBuf::from(v.trim_matches('"').replace("$HOME", &home.to_string_lossy())))
            .unwrap_or_else(|| home.join("Pictures"));
        q(&p.to_string_lossy())
    }
}
