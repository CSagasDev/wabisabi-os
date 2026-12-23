// Wabi Files · the Rust side: folders, disks and what is done with files, handed to QML as JSON.
// What can take a while (copy, move, the trash, mounting a disk, a folder's size) runs in its own thread: start()
// gives its number and poll() says which ones ended, so the window never freezes.
// Apps opened from here leave XDG_CONFIG_HOME out: in Wabi's test box it points to the project, and an app that
// inherited it made its files there (a new Brave profile…).
#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    extern "RustQt" {
        #[qobject]
        #[qml_element]
        type Folder = super::FolderRust;

        /// the user's home folder
        #[qinvokable]
        fn home(self: &Folder) -> QString;

        /// a folder: {"ok": true, "items": [{name, path, dir, link, size, mtime, hidden}]} or {"ok": false, "error": …}
        #[qinvokable]
        fn list(self: &Folder, path: &QString, hidden: bool) -> QString;

        /// changes when something is added, removed or renamed in the folder (to read it again)
        #[qinvokable]
        fn stamp(self: &Folder, path: &QString) -> QString;

        /// the user's folders (user-dirs.dirs): [{id: home|documents|downloads|pictures|music|videos, path}]
        #[qinvokable]
        fn places(self: &Folder) -> QString;

        /// the disks worth showing: [{dev, label, fstype, size, used, mount, system, removable}]
        #[qinvokable]
        fn disks(self: &Folder) -> QString;

        /// opens a file or folder with its app; "" or what went wrong
        #[qinvokable]
        fn open(self: &Folder, path: &QString) -> QString;

        /// a terminal in that folder
        #[qinvokable]
        fn terminal(self: &Folder, path: &QString) -> QString;

        /// the apps that can open it, the default first: [{id, name, default}]
        #[qinvokable]
        #[cxx_name = "openWithApps"]
        fn open_with_apps(self: &Folder, path: &QString) -> QString;

        /// opens it with that app (its .desktop id)
        #[qinvokable]
        #[cxx_name = "openWith"]
        fn open_with(self: &Folder, id: &QString, path: &QString) -> QString;

        /// a new folder; "" or what went wrong (exists, denied…)
        #[qinvokable]
        fn mkdir(self: &Folder, path: &QString) -> QString;

        /// a new empty file
        #[qinvokable]
        #[cxx_name = "newFile"]
        fn new_file(self: &Folder, path: &QString) -> QString;

        /// a new name in the same folder
        #[qinvokable]
        fn rename(self: &Folder, from: &QString, to: &QString) -> QString;

        /// a name not taken in that folder: "Nueva carpeta", "Nueva carpeta (2)"…
        #[qinvokable]
        #[cxx_name = "freeName"]
        fn free_name(self: &Folder, dir: &QString, name: &QString) -> QString;

        /// starts something long: copy · move (paths = JSON list, dest = folder) · trash · emptyTrash ·
        /// mount · unmount (paths = [device]) · size (paths = [folder]). Its number.
        #[qinvokable]
        fn start(self: &Folder, kind: &QString, paths: &QString, dest: &QString) -> QString;

        /// what is running and what ended since the last call: {"running": n, "done": [{id, kind, ok, msg}]}
        #[qinvokable]
        fn poll(self: &Folder) -> QString;

        /// the details of one: {size, items, mtime, mode, owner, mime, link}
        #[qinvokable]
        fn props(self: &Folder, path: &QString) -> QString;

        /// copies the paths to the system clipboard too (text/uri-list), so other apps can paste them
        #[qinvokable]
        #[cxx_name = "exportClipboard"]
        fn export_clipboard(self: &Folder, paths: &QString);

        /// files copied in another app (text/uri-list on the system clipboard): JSON list of paths
        #[qinvokable]
        #[cxx_name = "clipboardFiles"]
        fn clipboard_files(self: &Folder) -> QString;

        /// how each folder was left (its order and view): $XDG_STATE_HOME/wabi/files.json ("{}" the first time)
        #[qinvokable]
        #[cxx_name = "readState"]
        fn read_state(self: &Folder) -> QString;

        /// saves it (whole, at once: a half-written file is never read)
        #[qinvokable]
        #[cxx_name = "writeState"]
        fn write_state(self: &Folder, text: &QString);
    }
}

use cxx_qt_lib::QString;
use serde_json::{json, Value};
use std::fs;
use std::io;
use std::os::unix::fs::{MetadataExt, PermissionsExt};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::{Arc, Mutex};
use std::time::UNIX_EPOCH;

#[derive(Default)]
struct Ops {
    next: u32,
    running: u32,
    done: Vec<Value>,
}

#[derive(Default)]
pub struct FolderRust {
    ops: Arc<Mutex<Ops>>,
}

fn q(s: &str) -> QString {
    QString::from(s)
}

fn why(e: &io::Error) -> String {
    match e.kind() {
        io::ErrorKind::AlreadyExists => "exists".into(),
        io::ErrorKind::PermissionDenied => "denied".into(),
        io::ErrorKind::NotFound => "notfound".into(),
        _ => e.to_string(),
    }
}

fn home_dir() -> PathBuf {
    PathBuf::from(std::env::var("HOME").unwrap_or_default())
}

fn mtime(m: &fs::Metadata) -> u64 {
    m.modified().ok().and_then(|t| t.duration_since(UNIX_EPOCH).ok()).map(|d| d.as_secs()).unwrap_or(0)
}

/// a command detached from this window (setsid -f), without the test box's XDG_CONFIG_HOME
fn detached(args: &[&str], cwd: Option<&str>) -> String {
    let mut c = Command::new("setsid");
    c.arg("-f").args(args).env_remove("XDG_CONFIG_HOME").stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null());
    if let Some(d) = cwd {
        c.current_dir(d);
    }
    match c.status() {
        Ok(s) if s.success() => String::new(),
        Ok(_) => "failed".into(),
        Err(e) => why(&e),
    }
}

fn output(cmd: &str, args: &[&str]) -> String {
    Command::new(cmd).args(args).output().map(|o| String::from_utf8_lossy(&o.stdout).trim().to_string()).unwrap_or_default()
}

/// "name.ext" taken → "name (2).ext", "name (3).ext"…
fn free_path(dir: &Path, name: &str) -> PathBuf {
    let first = dir.join(name);
    if fs::symlink_metadata(&first).is_err() {
        return first;
    }
    let (stem, ext) = match name.rfind('.') {
        Some(i) if i > 0 => (&name[..i], &name[i..]),
        _ => (name, ""),
    };
    (2..)
        .map(|n| dir.join(format!("{stem} ({n}){ext}")))
        .find(|p| fs::symlink_metadata(p).is_err())
        .unwrap()
}

fn copy_tree(src: &Path, dst: &Path) -> io::Result<()> {
    let m = fs::symlink_metadata(src)?;
    if m.file_type().is_symlink() {
        std::os::unix::fs::symlink(fs::read_link(src)?, dst)
    } else if m.is_dir() {
        fs::create_dir(dst)?;
        for e in fs::read_dir(src)? {
            let e = e?;
            copy_tree(&e.path(), &dst.join(e.file_name()))?;
        }
        fs::set_permissions(dst, m.permissions())
    } else {
        fs::copy(src, dst).map(|_| ())
    }
}

fn dir_size(p: &Path) -> u64 {
    let Ok(m) = fs::symlink_metadata(p) else { return 0 };
    if m.is_dir() {
        fs::read_dir(p).map(|r| r.filter_map(|e| e.ok()).map(|e| dir_size(&e.path())).sum()).unwrap_or(0)
    } else {
        m.len()
    }
}

fn paths_of(json_list: &QString) -> Vec<PathBuf> {
    serde_json::from_str::<Vec<String>>(&json_list.to_string()).unwrap_or_default().into_iter().map(PathBuf::from).collect()
}

/// copy or move each one into dest: a taken name gets " (2)"; moving between disks copies and then removes
fn transfer(paths: &[PathBuf], dest: &Path, moving: bool) -> Result<String, String> {
    let mut done = 0;
    for src in paths {
        let Some(name) = src.file_name().map(|n| n.to_string_lossy().into_owned()) else { continue };
        if moving && src.parent() == Some(dest) {
            continue; // moved to where it already is
        }
        if dest.starts_with(src) {
            return Err("inside".into()); // a folder into itself
        }
        let target = free_path(dest, &name);
        let r = if moving {
            fs::rename(src, &target).or_else(|e| {
                if e.raw_os_error() == Some(18) {
                    // another disk (EXDEV): copy, then remove the original
                    copy_tree(src, &target)?;
                    if fs::symlink_metadata(src)?.is_dir() { fs::remove_dir_all(src) } else { fs::remove_file(src) }
                } else {
                    Err(e)
                }
            })
        } else {
            copy_tree(src, &target)
        };
        r.map_err(|e| why(&e))?;
        done += 1;
    }
    Ok(done.to_string())
}

fn run(cmd: &str, args: &[String]) -> Result<String, String> {
    match Command::new(cmd).args(args).output() {
        Ok(o) if o.status.success() => Ok(String::from_utf8_lossy(&o.stdout).trim().to_string()),
        Ok(o) => Err(String::from_utf8_lossy(&o.stderr).trim().lines().last().unwrap_or("failed").to_string()),
        Err(e) => Err(why(&e)),
    }
}

/// the .desktop file of an app id, in the usual folders
fn desktop_file(id: &str) -> Option<PathBuf> {
    let data_home = std::env::var("XDG_DATA_HOME").map(PathBuf::from).unwrap_or_else(|_| home_dir().join(".local/share"));
    let mut dirs = vec![data_home.join("applications"), data_home.join("flatpak/exports/share/applications")];
    let sys = std::env::var("XDG_DATA_DIRS").unwrap_or_else(|_| "/usr/local/share:/usr/share".into());
    dirs.extend(sys.split(':').map(|d| PathBuf::from(d).join("applications")));
    dirs.push(PathBuf::from("/var/lib/flatpak/exports/share/applications"));
    dirs.into_iter().map(|d| d.join(id)).find(|p| p.is_file())
}

/// an app's name in the user's language (Name[es]), or its Name
fn app_name(file: &Path) -> Option<String> {
    let text = fs::read_to_string(file).ok()?;
    let lang = std::env::var("LANG").unwrap_or_default();
    let short = lang.split(['_', '.']).next().unwrap_or("").to_string();
    let mut name = None;
    let mut local = None;
    for line in text.lines() {
        if line.starts_with('[') && line != "[Desktop Entry]" {
            break; // only the main section, not the actions
        }
        if let Some(v) = line.strip_prefix("Name=") {
            name.get_or_insert(v.to_string());
        } else if !short.is_empty() {
            if let Some(v) = line.strip_prefix(&format!("Name[{short}]=")) {
                local = Some(v.to_string());
            }
        }
    }
    local.or(name)
}

fn state_file() -> PathBuf {
    std::env::var("XDG_STATE_HOME").map(PathBuf::from).unwrap_or_else(|_| home_dir().join(".local/state")).join("wabi/files.json")
}

/// another of Wabi's apps: built in the project (while developing) or installed (/usr/bin)
fn sibling(name: &str) -> PathBuf {
    let built = crate::theme::root().join(format!("apps/{name}/target/release/{name}"));
    if built.is_file() { built } else { PathBuf::from(format!("/usr/bin/{name}")) }
}

fn percent(path: &str) -> String {
    path.bytes()
        .map(|b| match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'_' | b'.' | b'~' | b'/' => (b as char).to_string(),
            _ => format!("%{b:02X}"),
        })
        .collect()
}

fn unpercent(s: &str) -> String {
    let bytes = s.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%' && i + 2 < bytes.len() {
            if let Ok(b) = u8::from_str_radix(&s[i + 1..i + 3], 16) {
                out.push(b);
                i += 3;
                continue;
            }
        }
        out.push(bytes[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

impl qobject::Folder {
    fn home(&self) -> QString {
        q(&home_dir().to_string_lossy())
    }

    fn list(&self, path: &QString, hidden: bool) -> QString {
        let path = path.to_string();
        let read = match fs::read_dir(&path) {
            Ok(r) => r,
            Err(e) => return q(&json!({ "ok": false, "error": why(&e) }).to_string()),
        };
        let items: Vec<Value> = read
            .filter_map(|e| e.ok())
            .filter_map(|e| {
                let name = e.file_name().to_string_lossy().into_owned();
                let is_hidden = name.starts_with('.');
                if is_hidden && !hidden {
                    return None;
                }
                let lm = e.metadata().ok()?; // the entry itself (a link stays a link)
                let link = lm.file_type().is_symlink();
                let m = if link { fs::metadata(e.path()).unwrap_or(lm) } else { lm };
                Some(json!({
                    "name": name,
                    "path": e.path().to_string_lossy(),
                    "dir": m.is_dir(),
                    "link": link,
                    "size": if m.is_dir() { 0 } else { m.len() },
                    "mtime": mtime(&m),
                    "hidden": is_hidden,
                }))
            })
            .collect();
        q(&json!({ "ok": true, "items": items }).to_string())
    }

    fn stamp(&self, path: &QString) -> QString {
        let s = fs::metadata(path.to_string())
            .ok()
            .and_then(|m| m.modified().ok())
            .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
            .map(|d| d.as_nanos().to_string())
            .unwrap_or_default();
        q(&s)
    }

    fn places(&self) -> QString {
        let home = home_dir();
        let conf = std::env::var("XDG_CONFIG_HOME").map(PathBuf::from).unwrap_or_else(|_| home.join(".config"));
        let text = fs::read_to_string(conf.join("user-dirs.dirs"))
            .or_else(|_| fs::read_to_string(home.join(".config/user-dirs.dirs")))
            .unwrap_or_default();
        let dir_of = |key: &str, fallback: &str| -> PathBuf {
            text.lines()
                .find_map(|l| l.strip_prefix(&format!("XDG_{key}_DIR=")))
                .map(|v| PathBuf::from(v.trim_matches('"').replace("$HOME", &home.to_string_lossy())))
                .unwrap_or_else(|| home.join(fallback))
        };
        let mut out = vec![json!({ "id": "home", "path": home.to_string_lossy() })];
        for (id, key, fallback) in [
            ("downloads", "DOWNLOAD", "Downloads"),    // by how often they are used (his order)
            ("documents", "DOCUMENTS", "Documents"),
            ("pictures", "PICTURES", "Pictures"),
            ("videos", "VIDEOS", "Videos"),
            ("music", "MUSIC", "Music"),
        ] {
            let p = dir_of(key, fallback);
            if p.is_dir() && p != home {
                out.push(json!({ "id": id, "path": p.to_string_lossy() }));
            }
        }
        q(&Value::Array(out).to_string())
    }

    fn disks(&self) -> QString {
        let raw = output("lsblk", &["-J", "-b", "-o", "PATH,LABEL,FSTYPE,SIZE,FSUSED,FSSIZE,MOUNTPOINTS,RM,HOTPLUG,PARTTYPENAME"]);
        let tree: Value = serde_json::from_str(&raw).unwrap_or(Value::Null);
        let mut out = Vec::new();
        fn walk(v: &Value, out: &mut Vec<Value>) {
            if let Some(a) = v.as_array() {
                a.iter().for_each(|x| walk(x, out));
                return;
            }
            if let Some(children) = v.get("children") {
                walk(children, out);
            }
            let fstype = v["fstype"].as_str().unwrap_or("");
            let parttype = v["parttypename"].as_str().unwrap_or("");
            let mounts: Vec<String> =
                v["mountpoints"].as_array().map(|a| a.iter().filter_map(|m| m.as_str().map(String::from)).collect()).unwrap_or_default();
            let usable = ["ext4", "ext3", "btrfs", "xfs", "f2fs", "ntfs", "ntfs3", "exfat", "vfat"].contains(&fstype);
            let hidden = parttype.contains("EFI") || parttype.contains("recovery") || parttype.contains("Recovery")
                || mounts.iter().any(|m| m == "/boot" || m == "/efi" || m == "/boot/efi");
            if !usable || hidden {
                return;
            }
            let system = mounts.iter().any(|m| m == "/");
            let mount = if system { "/".to_string() } else { mounts.first().cloned().unwrap_or_default() };
            out.push(json!({
                "dev": v["path"],
                "label": v["label"],
                "fstype": fstype,
                "size": v["fssize"].as_u64().or(v["size"].as_u64()).unwrap_or(0),
                "used": v["fsused"].as_u64().unwrap_or(0),
                "mount": mount,
                "system": system,
                "removable": v["rm"].as_bool().unwrap_or(false) || v["hotplug"].as_bool().unwrap_or(false),
            }));
        }
        walk(&tree["blockdevices"], &mut out);
        out.sort_by_key(|d| (!d["system"].as_bool().unwrap_or(false), d["removable"].as_bool().unwrap_or(false)));
        q(&Value::Array(out).to_string())
    }

    fn open(&self, path: &QString) -> QString {
        let path = path.to_string();
        // pictures open in Wabi's own viewer (apps/wabiview) and notes in its editor (apps/wabitext), when they are
        // built; the rest with their app
        let picture = Path::new(&path).extension().map(|e| {
            ["png", "jpg", "jpeg", "gif", "webp", "bmp", "svg", "avif", "jxl", "tif", "tiff", "ico"].contains(&e.to_string_lossy().to_lowercase().as_str())
        });
        let viewer = sibling("wabiview");
        if picture == Some(true) && viewer.is_file() {
            return q(&detached(&[&viewer.to_string_lossy(), &path], None));
        }
        // notes and plain text files: in Wabi's own editor (apps/wabitext); code stays with the user's app
        let note = Path::new(&path).extension().map(|e| ["txt", "md", "log", "conf", "ini", "csv"].contains(&e.to_string_lossy().to_lowercase().as_str()));
        let editor = sibling("wabitext");
        if note == Some(true) && editor.is_file() {
            return q(&detached(&[&editor.to_string_lossy(), &path], None));
        }
        q(&detached(&["xdg-open", &path], None))
    }

    fn terminal(&self, path: &QString) -> QString {
        let term = std::env::var("TERMINAL").unwrap_or_else(|_| "foot".into());
        q(&detached(&[&term], Some(&path.to_string())))
    }

    fn open_with_apps(&self, path: &QString) -> QString {
        let path = path.to_string();
        let mime = output("xdg-mime", &["query", "filetype", &path]);
        let default = output("xdg-mime", &["query", "default", &mime]);
        let mut ids: Vec<String> = Vec::new();
        if !default.is_empty() {
            ids.push(default.clone());
        }
        for line in output("gio", &["mime", &mime]).lines() {
            let id = line.trim();
            if id.ends_with(".desktop") && !ids.iter().any(|x| x == id) {
                ids.push(id.to_string());
            }
        }
        let apps: Vec<Value> = ids
            .into_iter()
            .filter_map(|id| {
                let file = desktop_file(&id)?;
                Some(json!({ "id": id, "name": app_name(&file).unwrap_or_else(|| id.clone()), "default": id == default }))
            })
            .collect();
        q(&json!({ "mime": mime, "apps": apps }).to_string())
    }

    fn open_with(&self, id: &QString, path: &QString) -> QString {
        let id = id.to_string();
        q(&detached(&["gtk-launch", id.trim_end_matches(".desktop"), &path.to_string()], None))
    }

    fn mkdir(&self, path: &QString) -> QString {
        q(&fs::create_dir(path.to_string()).err().map(|e| why(&e)).unwrap_or_default())
    }

    fn new_file(&self, path: &QString) -> QString {
        q(&fs::File::create_new(path.to_string()).err().map(|e| why(&e)).unwrap_or_default())
    }

    fn rename(&self, from: &QString, to: &QString) -> QString {
        let (from, to) = (from.to_string(), to.to_string());
        if fs::symlink_metadata(&to).is_ok() {
            return q("exists");
        }
        q(&fs::rename(&from, &to).err().map(|e| why(&e)).unwrap_or_default())
    }

    fn free_name(&self, dir: &QString, name: &QString) -> QString {
        let p = free_path(Path::new(&dir.to_string()), &name.to_string());
        q(&p.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default())
    }

    fn start(&self, kind: &QString, paths: &QString, dest: &QString) -> QString {
        let kind = kind.to_string();
        let paths = paths_of(paths);
        let dest = PathBuf::from(dest.to_string());
        let ops = self.ops.clone();
        let id = {
            let mut o = ops.lock().unwrap();
            o.next += 1;
            o.running += 1;
            o.next
        };
        std::thread::spawn(move || {
            let as_args = |p: &[PathBuf]| p.iter().map(|x| x.to_string_lossy().into_owned()).collect::<Vec<_>>();
            let r: Result<String, String> = match kind.as_str() {
                "copy" => transfer(&paths, &dest, false),
                "move" => transfer(&paths, &dest, true),
                "trash" => run("gio", &[vec!["trash".into(), "--".into()], as_args(&paths)].concat()),
                "emptyTrash" => run("gio", &["trash".into(), "--empty".into()]),
                "mount" => run("udisksctl", &[vec!["mount".into(), "-b".into()], as_args(&paths)].concat())
                    // "Mounted /dev/sdb1 at /run/media/user/USB" → the folder
                    .map(|out| out.rsplit(" at ").next().unwrap_or("").trim_end_matches('.').to_string()),
                "unmount" => run("udisksctl", &[vec!["unmount".into(), "-b".into()], as_args(&paths)].concat()),
                "size" => Ok(paths.iter().map(|p| dir_size(p)).sum::<u64>().to_string()),
                _ => Err("unknown".into()),
            };
            let mut o = ops.lock().unwrap();
            o.running -= 1;
            let (ok, msg) = match r { Ok(m) => (true, m), Err(m) => (false, m) };
            o.done.push(json!({ "id": id, "kind": kind, "ok": ok, "msg": msg }));
        });
        q(&id.to_string())
    }

    fn poll(&self) -> QString {
        let mut o = self.ops.lock().unwrap();
        let done = std::mem::take(&mut o.done);
        q(&json!({ "running": o.running, "done": done }).to_string())
    }

    fn props(&self, path: &QString) -> QString {
        let path = path.to_string();
        let Ok(lm) = fs::symlink_metadata(&path) else { return q("{}") };
        let link = lm.file_type().is_symlink().then(|| fs::read_link(&path).ok()).flatten();
        let m = fs::metadata(&path).unwrap_or(lm);
        let mode = m.permissions().mode();
        let rwx: String = (0..9).rev().map(|i| if mode & (1 << i) != 0 { "rwx".as_bytes()[(8 - i) % 3] as char } else { '-' }).collect();
        let owner = fs::read_to_string("/etc/passwd")
            .ok()
            .and_then(|t| t.lines().find(|l| l.split(':').nth(2) == Some(&m.uid().to_string())).map(|l| l.split(':').next().unwrap_or("").to_string()))
            .unwrap_or_else(|| m.uid().to_string());
        q(&json!({
            "size": if m.is_dir() { 0 } else { m.len() },
            "items": if m.is_dir() { fs::read_dir(&path).map(|r| r.count()).unwrap_or(0) } else { 0 },
            "dir": m.is_dir(),
            "mtime": mtime(&m),
            "mode": rwx,
            "owner": owner,
            "mime": output("xdg-mime", &["query", "filetype", &path]),
            "link": link.map(|l| l.to_string_lossy().into_owned()),
        })
        .to_string())
    }

    fn export_clipboard(&self, paths: &QString) {
        let uris: String = paths_of(paths).iter().map(|p| format!("file://{}\r\n", percent(&p.to_string_lossy()))).collect();
        if let Ok(mut child) = Command::new("wl-copy").args(["--type", "text/uri-list"]).stdin(Stdio::piped()).spawn() {
            use std::io::Write;
            if let Some(mut stdin) = child.stdin.take() {
                let _ = stdin.write_all(uris.as_bytes());
            }
            std::thread::spawn(move || { let _ = child.wait(); });
        }
    }

    fn read_state(&self) -> QString {
        q(&fs::read_to_string(state_file()).unwrap_or_else(|_| "{}".into()))
    }

    fn write_state(&self, text: &QString) {
        let f = state_file();
        if let Some(dir) = f.parent() {
            let _ = fs::create_dir_all(dir);
        }
        let tmp = f.with_extension("json.tmp");
        if fs::write(&tmp, text.to_string()).is_ok() {
            let _ = fs::rename(&tmp, &f);
        }
    }

    fn clipboard_files(&self) -> QString {
        let types = output("wl-paste", &["--list-types"]);
        if !types.lines().any(|t| t == "text/uri-list") {
            return q("[]");
        }
        let list: Vec<String> = output("wl-paste", &["--type", "text/uri-list"])
            .lines()
            .filter_map(|l| l.trim().strip_prefix("file://").map(unpercent))
            .collect();
        q(&serde_json::to_string(&list).unwrap_or_else(|_| "[]".into()))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn scratch(name: &str) -> PathBuf {
        let d = std::env::temp_dir().join(format!("wabifiles-test-{name}-{}", std::process::id()));
        let _ = fs::remove_dir_all(&d);
        fs::create_dir_all(&d).unwrap();
        d
    }

    #[test]
    fn taken_names_get_a_number() {
        let d = scratch("names");
        fs::write(d.join("foto.jpg"), "x").unwrap();
        fs::write(d.join("foto (2).jpg"), "x").unwrap();
        assert_eq!(free_path(&d, "foto.jpg").file_name().unwrap(), "foto (3).jpg");
        assert_eq!(free_path(&d, "nueva").file_name().unwrap(), "nueva");
        fs::remove_dir_all(d).unwrap();
    }

    #[test]
    fn copy_and_move_folders() {
        let d = scratch("ops");
        fs::create_dir_all(d.join("a/sub")).unwrap();
        fs::write(d.join("a/sub/f.txt"), "hola").unwrap();
        fs::create_dir(d.join("dest")).unwrap();
        // copy a folder with what it holds, twice: the second gets "(2)"
        assert_eq!(transfer(&[d.join("a")], &d.join("dest"), false), Ok("1".into()));
        assert_eq!(transfer(&[d.join("a")], &d.join("dest"), false), Ok("1".into()));
        assert_eq!(fs::read_to_string(d.join("dest/a/sub/f.txt")).unwrap(), "hola");
        assert!(d.join("dest/a (2)/sub/f.txt").exists());
        // a folder into itself: refused
        assert_eq!(transfer(&[d.join("a")], &d.join("a/sub"), true), Err("inside".into()));
        // move: it leaves its place
        assert_eq!(transfer(&[d.join("a")], &d.join("dest"), true), Ok("1".into()));
        assert!(!d.join("a").exists() && d.join("dest/a (3)/sub/f.txt").exists());
        fs::remove_dir_all(d).unwrap();
    }

    #[test]
    fn uris_round_trip() {
        let p = "/home/u/Mis fotos/año ñ #1.png";
        assert_eq!(unpercent(&percent(p)), p);
        assert!(percent(p).contains("Mis%20fotos"));
    }
}
