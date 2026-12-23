// Wabi installer · package lists. The official lists live in packages/*.txt (there is no other);
// the installer only reads them. Here: parsing and the hardware-dependent choice.

use crate::system::{Cpu, Hardware};
use std::path::{Path, PathBuf};

/// In the lists but not for the installed system: they are only for the live USB / not publishable yet.
const LIVE_ONLY: [&str; 1] = ["wabi-installer"];
const NOT_PUBLISHABLE_YET: [&str; 0] = []; // packages waiting for their author's permission

/// Why a package of the own-repo list is not installed.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Excluded {
    LiveOnly,
    NotPublishable,
}

impl Excluded {
    /// i18n key of the plan note (the text comes from the language files, not from here).
    pub fn note_key(self) -> &'static str {
        match self {
            Excluded::LiveOnly => "plan.note.excluded_live",
            Excluded::NotPublishable => "plan.note.excluded_unpublished",
        }
    }
}

#[derive(Debug, Clone, Default)]
pub struct Packages {
    /// Arch repos (packages/official.txt)
    pub official: Vec<String>,
    /// CachyOS repo (packages/cachyos.txt): the kernel and the boot
    pub cachyos: Vec<String>,
    /// Wabi own repo (packages/wabi.txt), minus the live-only / not-yet ones
    pub own_repo: Vec<String>,
    /// AUR, by browser (packages/aur.txt)
    pub aur: Vec<String>,
    /// lines of packages/hardware.txt: (label, packages)
    pub detection: Vec<(String, Vec<String>)>,
    /// things left out on purpose, for the plan to say so
    pub excluded: Vec<(String, Excluded)>,
}

/// Words of a list: comments (# ...) and the "(...)" notes are dropped.
fn words(text: &str) -> Vec<String> {
    text.lines()
        .map(|l| l.split('#').next().unwrap_or(""))
        .flat_map(|l| l.split_whitespace())
        .map(String::from)
        .collect()
}

/// Where the lists are: --packages-dir, $WABI_PACKAGES_DIR, ./packages, ../packages, installed copy.
pub fn find_dir(explicit: Option<&Path>) -> Option<PathBuf> {
    let mut cands: Vec<PathBuf> = Vec::new();
    if let Some(p) = explicit {
        cands.push(p.to_path_buf());
    }
    if let Ok(p) = std::env::var("WABI_PACKAGES_DIR") {
        cands.push(p.into());
    }
    cands.extend(["packages", "../packages", "/usr/share/wabi/packages"].map(PathBuf::from));
    cands.into_iter().find(|p| p.join("official.txt").is_file())
}

pub fn load(dir: &Path) -> Result<Packages, String> {
    let read =
        |name: &str| std::fs::read_to_string(dir.join(name)).map_err(|e| format!("{}/{name}: {e}", dir.display()));
    let mut p = Packages {
        official: words(&read("official.txt")?),
        cachyos: words(&read("cachyos.txt")?),
        ..Default::default()
    };
    for w in words(&read("wabi.txt")?) {
        if LIVE_ONLY.contains(&w.as_str()) {
            p.excluded.push((w, Excluded::LiveOnly));
        } else if NOT_PUBLISHABLE_YET.contains(&w.as_str()) {
            p.excluded.push((w, Excluded::NotPublishable));
        } else {
            p.own_repo.push(w);
        }
    }
    p.aur = words(&read("aur.txt")?);
    for line in read("hardware.txt")?.lines() {
        let line = line.split('#').next().unwrap_or("").trim();
        if let Some((label, pkgs)) = line.split_once('→') {
            let pkgs = pkgs.trim();
            // "(nouveau, ya en el kernel) mesa": text in parentheses is a note, not a package
            let mut names = Vec::new();
            let mut depth = 0;
            for w in pkgs.split_whitespace() {
                if w.starts_with('(') {
                    depth += 1;
                }
                if depth == 0 {
                    names.push(w.to_string());
                }
                if w.ends_with(')') {
                    depth -= 1;
                }
            }
            p.detection.push((label.trim().to_string(), names));
        }
    }
    Ok(p)
}

/// First Nvidia id that the open kernel modules support: Turing (RTX 20 / GTX 16) and newer.
const NVIDIA_OPEN_FIRST_DEVICE: u16 = 0x1e00;

/// Which lines of hardware.txt apply to this hardware. Returns (label, packages).
/// The match is by the label's words; a label not recognised is reported in `unknown`.
pub fn detected<'a>(p: &'a Packages, hw: &Hardware) -> (Vec<(&'a str, &'a [String])>, Vec<&'a str>) {
    let has = |vendor: u16| hw.gpus.iter().any(|g| g.vendor_id() == vendor);
    let nvidia_new = hw
        .gpus
        .iter()
        .any(|g| g.vendor_id() == 0x10de && g.device_id() >= NVIDIA_OPEN_FIRST_DEVICE);
    let nvidia_old = hw
        .gpus
        .iter()
        .any(|g| g.vendor_id() == 0x10de && g.device_id() < NVIDIA_OPEN_FIRST_DEVICE);
    let mut picked = Vec::new();
    let mut unknown = Vec::new();
    for (label, pkgs) in &p.detection {
        let l = label.to_lowercase();
        let applies = if l.starts_with("cpu intel") {
            hw.cpu == Cpu::Intel
        } else if l.starts_with("cpu amd") {
            hw.cpu == Cpu::Amd
        } else if l.starts_with("gpu nvidia old") {
            nvidia_old
        } else if l.starts_with("gpu nvidia") {
            nvidia_new
        } else if l.starts_with("gpu amd") {
            has(0x1002)
        } else if l.starts_with("gpu intel") {
            has(0x8086)
        } else if l.starts_with("bluetooth") {
            hw.bluetooth
        } else if l.starts_with("broadcom") {
            hw.wifi_broadcom
        } else if l.starts_with("laptop") {
            hw.laptop
        } else {
            unknown.push(label.as_str());
            false
        };
        if applies {
            picked.push((label.as_str(), pkgs.as_slice()));
        }
    }
    (picked, unknown)
}

/// Final list for pacstrap: official + detected + CachyOS + own repo, no repeats, in order.
pub fn pacstrap_list(p: &Packages, hw: &Hardware) -> Vec<String> {
    let (picked, _) = detected(p, hw);
    let mut out: Vec<String> = Vec::new();
    let all = p
        .official
        .iter()
        .chain(picked.iter().flat_map(|(_, v)| v.iter()))
        .chain(p.cachyos.iter())
        .chain(p.own_repo.iter());
    for name in all {
        if !out.iter().any(|o| o == name) {
            out.push(name.clone());
        }
    }
    out
}

/// Browsers that come from a repo: installed with everything else.
pub fn repo_for(browser: &str) -> Option<&'static str> {
    match browser {
        "firefox" => Some("firefox"),
        "brave" => Some("brave-bin"), // CachyOS repo
        _ => None,
    }
}

pub fn aur_for(browser: &str) -> Option<&'static str> {
    match browser {
        "chrome" => Some("google-chrome"),
        _ => None,
    }
}
