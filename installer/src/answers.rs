// Wabi installer · everything the user decides, in one place. The TUI fills it in and
// `--answers file.toml` reads it. Validation and the final disk target are resolved here.

use crate::disk::{self, Gap, Target};
use crate::system::Hardware;
use serde::{Deserialize, Serialize};
use std::path::Path;

#[derive(Debug, Clone, Copy, Default, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "kebab-case")]
pub enum DiskMode {
    /// 1 · the whole disk
    #[default]
    WholeDisk,
    /// 2 · free space or an existing partition (erased)
    FreeSpace,
    /// 3 · shrink a partition
    Shrink,
    /// 4 · reinstall keeping files (only if a Wabi install is detected)
    Reinstall,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub struct NetworkAnswers {
    /// Wi-Fi chosen in step 2 (the password is only held in memory, never in the plan)
    pub wifi_ssid: String,
    #[serde(skip)]
    pub wifi_password: String,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub struct DiskAnswers {
    pub mode: DiskMode,
    /// /dev/nvme0n1
    pub disk: String,
    /// free-space: partition to erase (empty = use a gap) · shrink: partition to shrink
    pub partition: String,
    /// free-space without `partition`: start of the gap in MiB (empty = the biggest one)
    pub gap_start_mib: Option<u64>,
    /// shrink: GiB that go to Wabi
    pub size_gib: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub struct UserAnswers {
    pub name: String,
    /// never serialized; the plan only refers to $WABI_PASSWORD
    #[serde(skip_serializing)]
    pub password: String,
    /// sign in (SDDM) and unlock the screen without asking for the password
    pub no_password_login: bool,
    /// LUKS with this same password
    pub encrypt: bool,
}

impl Default for UserAnswers {
    fn default() -> Self {
        UserAnswers {
            name: String::new(),
            password: String::new(),
            no_password_login: false,
            encrypt: true,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub struct SystemAnswers {
    pub timezone: String,
    pub hostname: String,
}

impl Default for SystemAnswers {
    fn default() -> Self {
        SystemAnswers {
            timezone: "UTC".into(),
            hostname: "wabi".into(),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub struct SoftwareAnswers {
    /// "brave", "firefox", "chrome"
    pub browsers: Vec<String>,
    /// laptops only: swapfile the size of the RAM + resume=
    pub hibernate: bool,
}

impl Default for SoftwareAnswers {
    fn default() -> Self {
        SoftwareAnswers {
            browsers: vec!["brave".into()],
            hibernate: false,
        }
    }
}

pub const BROWSERS: [&str; 3] = ["brave", "firefox", "chrome"];

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub struct Answers {
    /// glibc locale, e.g. es_GT.UTF-8
    pub language: String,
    /// console keymap, e.g. la-latin1
    pub keyboard: String,
    /// X11/Wayland layout; empty = derived from the keymap
    pub xkb_layout: String,
    pub xkb_variant: String,
    pub network: NetworkAnswers,
    pub disk: DiskAnswers,
    pub user: UserAnswers,
    pub system: SystemAnswers,
    pub software: SoftwareAnswers,
    /// "I understand what will be done" (the TUI asks for it in the summary)
    pub confirm: bool,
}

impl Default for Answers {
    fn default() -> Self {
        Answers {
            language: "es_MX.UTF-8".into(),
            keyboard: "la-latin1".into(),
            xkb_layout: String::new(),
            xkb_variant: String::new(),
            network: NetworkAnswers::default(),
            disk: DiskAnswers::default(),
            user: UserAnswers::default(),
            system: SystemAnswers::default(),
            software: SoftwareAnswers::default(),
            confirm: false,
        }
    }
}

impl Answers {
    pub fn load(path: &Path) -> Result<Answers, String> {
        let text = std::fs::read_to_string(path).map_err(|e| format!("{}: {e}", path.display()))?;
        toml::from_str(&text).map_err(|e| format!("{}: {e}", path.display()))
    }

    /// Two-letter code of the interface language (es_GT.UTF-8 -> es).
    pub fn ui_language(&self) -> String {
        self.language.split(['_', '.']).next().unwrap_or("es").to_string()
    }

    pub fn browser(&self, name: &str) -> bool {
        self.software.browsers.iter().any(|b| b == name)
    }
}

/// A validation problem: step it belongs to, i18n key and arguments for the text.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Problem {
    pub step: u8,
    pub key: &'static str,
    pub args: Vec<String>,
}

fn problem(step: u8, key: &'static str, args: &[&str]) -> Problem {
    Problem {
        step,
        key,
        args: args.iter().map(|s| s.to_string()).collect(),
    }
}

pub fn valid_user_name(name: &str) -> bool {
    const RESERVED: [&str; 8] = ["root", "admin", "daemon", "bin", "nobody", "sddm", "git", "http"];
    let mut chars = name.chars();
    let first_ok = chars.next().is_some_and(|c| c.is_ascii_lowercase() || c == '_');
    first_ok
        && name.len() <= 32
        && name
            .chars()
            .all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '_' || c == '-')
        && !RESERVED.contains(&name)
}

pub fn valid_hostname(name: &str) -> bool {
    !name.is_empty()
        && name.len() <= 63
        && !name.starts_with('-')
        && !name.ends_with('-')
        && name.chars().all(|c| c.is_ascii_alphanumeric() || c == '-')
}

/// Everything the user said, checked against the hardware. Empty = ready to build the plan.
pub fn validate(a: &Answers, hw: &Hardware) -> Vec<Problem> {
    let mut v = Vec::new();
    if a.language.is_empty() {
        v.push(problem(1, "val.language", &[]));
    }
    if a.keyboard.is_empty() {
        v.push(problem(1, "val.keyboard", &[]));
    }
    if !hw.uefi {
        v.push(problem(3, "val.no_uefi", &[]));
    }
    if let Err(p) = resolve_target(a, hw) {
        v.push(p);
    }
    if !valid_user_name(&a.user.name) {
        v.push(problem(4, "val.user_name", &[]));
    }
    // any password: how long it is, each one decides. Only that there is one (sudo and the encryption need it)
    if a.user.password.is_empty() {
        v.push(problem(4, "val.password_empty", &[]));
    }
    if !valid_hostname(&a.system.hostname) {
        v.push(problem(5, "val.hostname", &[]));
    }
    if a.system.timezone.is_empty() {
        v.push(problem(5, "val.timezone", &[]));
    }
    if a.software.hibernate && !hw.laptop {
        v.push(problem(6, "val.hibernate_laptop", &[]));
    }
    for b in &a.software.browsers {
        if !BROWSERS.contains(&b.as_str()) {
            v.push(problem(6, "val.browser", &[b]));
        }
    }
    v
}

/// Turns the disk answers into a concrete target, or says why it cannot be done.
pub fn resolve_target(a: &Answers, hw: &Hardware) -> Result<Target, Problem> {
    let d = &a.disk;
    let min = disk::minimum_sectors(a.software.hibernate, hw.ram_mib);
    let need = disk::size_text(min);
    let find_disk = |path: &str| hw.disks.iter().find(|x| x.path == path);

    if d.mode == DiskMode::Reinstall {
        let (disk, efi, root) = disk::find_wabi(hw).ok_or_else(|| problem(3, "val.disk.no_wabi", &[]))?;
        if !d.disk.is_empty() && d.disk != disk.path {
            return Err(problem(3, "val.disk.no_wabi", &[]));
        }
        if disk.in_use {
            return Err(problem(3, "val.disk.in_use", &[&disk.path]));
        }
        return Ok(Target::Reinstall {
            disk: disk.path.clone(),
            efi: efi.clone(),
            root: root.clone(),
            encrypted: root.fstype == "crypto_LUKS",
        });
    }

    if d.disk.is_empty() {
        return Err(problem(3, "val.disk.none", &[]));
    }
    let disk = find_disk(&d.disk).ok_or_else(|| problem(3, "val.disk.unknown", &[&d.disk]))?;
    if disk.in_use {
        return Err(problem(3, "val.disk.in_use", &[&disk.path]));
    }

    match d.mode {
        DiskMode::WholeDisk => {
            let t = Target::WholeDisk {
                disk: disk.path.clone(),
            };
            if t.space(hw) < min {
                return Err(problem(3, "val.disk.too_small", &[&disk.path, &need]));
            }
            Ok(t)
        }
        DiskMode::FreeSpace => {
            if !d.partition.is_empty() {
                let p = disk
                    .partitions
                    .iter()
                    .find(|p| p.path == d.partition)
                    .ok_or_else(|| problem(3, "val.disk.unknown", &[&d.partition]))?;
                if let Some(key) = disk::why_not_reuse(disk, p, min) {
                    return Err(Problem {
                        step: 3,
                        key,
                        args: vec![p.path.clone()],
                    });
                }
                let gap = disk::gap_after_erase(disk, p);
                if gap.sectors() < min {
                    return Err(problem(3, "val.disk.too_small", &[&p.path, &need]));
                }
                return Ok(Target::Gap {
                    disk: disk.path.clone(),
                    gap,
                    erase: Some(p.clone()),
                });
            }
            let gaps = disk::gaps(disk);
            let gap: Option<Gap> = match d.gap_start_mib {
                Some(m) => gaps.iter().copied().find(|g| g.start / disk::MIB == m),
                None => gaps.iter().copied().max_by_key(|g| g.sectors()),
            };
            let gap = gap.ok_or_else(|| problem(3, "val.disk.no_gap", &[&disk.path]))?;
            if gap.sectors() < min {
                return Err(problem(3, "val.disk.too_small", &[&disk.path, &need]));
            }
            Ok(Target::Gap {
                disk: disk.path.clone(),
                gap,
                erase: None,
            })
        }
        DiskMode::Shrink => {
            let p = disk
                .partitions
                .iter()
                .find(|p| p.path == d.partition)
                .ok_or_else(|| problem(3, "val.disk.unknown", &[&d.partition]))?;
            if let Some(key) = disk::why_not_shrink(p, min) {
                return Err(Problem {
                    step: 3,
                    key,
                    args: vec![p.path.clone()],
                });
            }
            let share = d.size_gib * disk::GIB;
            if share < min {
                return Err(problem(3, "val.disk.too_small", &[&p.path, &need]));
            }
            if share + disk::SHRINK_MARGIN_GIB * disk::GIB > p.sectors {
                return Err(problem(
                    3,
                    "val.disk.leaves_too_little",
                    &[&p.path, &disk::SHRINK_MARGIN_GIB.to_string()],
                ));
            }
            let new_size = p.sectors - share;
            let gap = disk::gap_after_shrink(disk, p, new_size);
            Ok(Target::Shrink {
                disk: disk.path.clone(),
                partition: p.clone(),
                new_size,
                gap,
            })
        }
        DiskMode::Reinstall => unreachable!(),
    }
}
