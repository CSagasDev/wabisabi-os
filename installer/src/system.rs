// Wabi installer · system reads. EVERYTHING here is read-only: /proc, /sys, lsblk, localectl,
// timedatectl and nmcli without changing anything. Whatever needs root or mounting goes in the plan.

use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::fs;
use std::path::Path;
use std::process::Command;

#[derive(Debug, Clone, Copy, Default, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "lowercase")]
pub enum Cpu {
    Intel,
    Amd,
    #[default]
    Other,
}

/// Video card by PCI id (hex without 0x), which is what decides the driver.
#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub struct Gpu {
    pub vendor: String,
    pub device: String,
}

impl Gpu {
    pub fn vendor_id(&self) -> u16 {
        u16::from_str_radix(self.vendor.trim_start_matches("0x"), 16).unwrap_or(0)
    }
    pub fn device_id(&self) -> u16 {
        u16::from_str_radix(self.device.trim_start_matches("0x"), 16).unwrap_or(0)
    }
    pub fn brand(&self) -> &'static str {
        match self.vendor_id() {
            0x10de => "NVIDIA",
            0x1002 => "AMD",
            0x8086 => "Intel",
            _ => "other",
        }
    }
}

/// Sizes in 512-byte sectors (what /sys gives). In test .toml files MiB can be used instead.
#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub struct Partition {
    pub path: String,
    pub number: u32,
    pub start: u64,
    pub sectors: u64,
    pub fstype: String,
    pub label: String,
    pub gpt_label: String,
    pub gpt_type: String,
    pub partuuid: String,
    pub mounted: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub start_mib: Option<u64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub mib: Option<u64>,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub struct Disk {
    pub path: String,
    pub model: String,
    pub sectors: u64,
    /// "gpt", "dos" or empty (new disk without a table)
    pub table: String,
    pub removable: bool,
    /// something on this disk is mounted right now (on the real USB it could not be touched)
    pub in_use: bool,
    pub partitions: Vec<Partition>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub gib: Option<u64>,
}

/// What the real installer would read from the Windows registry (mounted read-only).
/// In simulation it cannot be mounted: it stays None and the plan reads it at install time.
#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub struct WindowsReading {
    /// RealTimeIsUniversal == 1
    pub utc_clock: Option<bool>,
    pub fast_startup: Option<bool>,
    pub hibernated: Option<bool>,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub struct Hardware {
    pub cpu: Cpu,
    pub cpu_name: String,
    pub gpus: Vec<Gpu>,
    pub wifi: bool,
    pub wifi_broadcom: bool,
    pub bluetooth: bool,
    pub laptop: bool,
    pub ram_mib: u64,
    pub uefi: bool,
    pub disks: Vec<Disk>,
    pub windows: WindowsReading,
    /// true when it came from a test .toml (the plan says so)
    #[serde(skip)]
    pub simulated: bool,
}

impl Hardware {
    /// Turns the MiB/GiB of test .toml files into sectors and fills in partition numbers.
    pub fn normalize(&mut self) {
        for d in &mut self.disks {
            if d.sectors == 0 {
                d.sectors = d.gib.unwrap_or(0) * 1024 * 1024 * 2;
            }
            for p in &mut d.partitions {
                if let Some(m) = p.start_mib {
                    p.start = m * 2048;
                }
                if let Some(m) = p.mib {
                    p.sectors = m * 2048;
                }
                if p.number == 0 {
                    p.number = trailing_number(&p.path);
                }
            }
            d.partitions.sort_by_key(|p| p.start);
            if !d.in_use {
                d.in_use = d.partitions.iter().any(|p| p.mounted);
            }
        }
    }

    pub fn load(path: &Path) -> Result<Hardware, String> {
        let text = fs::read_to_string(path).map_err(|e| format!("{}: {e}", path.display()))?;
        let mut hw: Hardware = toml::from_str(&text).map_err(|e| format!("{}: {e}", path.display()))?;
        hw.simulated = true;
        hw.normalize();
        Ok(hw)
    }
}

fn trailing_number(path: &str) -> u32 {
    let digits: String = path.chars().rev().take_while(|c| c.is_ascii_digit()).collect();
    digits.chars().rev().collect::<String>().parse().unwrap_or(0)
}

fn read(path: impl AsRef<Path>) -> String {
    fs::read_to_string(path)
        .map(|s| s.trim().to_string())
        .unwrap_or_default()
}

/// Runs a read-only program; if it is missing or fails, returns empty (the installer carries on).
pub fn output(program: &str, args: &[&str]) -> String {
    Command::new(program)
        .args(args)
        .output()
        .ok()
        .filter(|o| o.status.success())
        .map(|o| String::from_utf8_lossy(&o.stdout).into_owned())
        .unwrap_or_default()
}

pub fn detect() -> Hardware {
    let cpuinfo = read("/proc/cpuinfo");
    let field = |name: &str| {
        cpuinfo
            .lines()
            .find(|l| l.starts_with(name))
            .and_then(|l| l.split_once(':'))
            .map(|(_, v)| v.trim().to_string())
            .unwrap_or_default()
    };
    let cpu = match field("vendor_id").as_str() {
        "GenuineIntel" => Cpu::Intel,
        "AuthenticAMD" => Cpu::Amd,
        _ => Cpu::Other,
    };

    // PCI from /sys: same as lspci -n without depending on pciutils
    let mut gpus = Vec::new();
    let mut wifi_broadcom = false;
    if let Ok(dir) = fs::read_dir("/sys/bus/pci/devices") {
        for e in dir.flatten() {
            let class = read(e.path().join("class"));
            let vendor = read(e.path().join("vendor"));
            let device = read(e.path().join("device"));
            if class.starts_with("0x03") {
                gpus.push(Gpu {
                    vendor: vendor.trim_start_matches("0x").into(),
                    device: device.trim_start_matches("0x").into(),
                });
            } else if class.starts_with("0x0280") && vendor == "0x14e4" {
                wifi_broadcom = true;
            }
        }
    }

    let wifi = fs::read_dir("/sys/class/net")
        .map(|d| d.flatten().any(|e| e.path().join("wireless").exists()))
        .unwrap_or(false);
    let bluetooth = fs::read_dir("/sys/class/bluetooth")
        .map(|d| d.flatten().any(|e| e.file_name().to_string_lossy().starts_with("hci")))
        .unwrap_or(false);

    // laptop: by chassis type or by a battery of the machine (not a mouse's: scope=Device)
    let chassis: u32 = read("/sys/class/dmi/id/chassis_type").parse().unwrap_or(0);
    let battery = fs::read_dir("/sys/class/power_supply")
        .map(|d| {
            d.flatten()
                .any(|e| read(e.path().join("type")) == "Battery" && read(e.path().join("scope")) != "Device")
        })
        .unwrap_or(false);
    let laptop = matches!(chassis, 8 | 9 | 10 | 11 | 14 | 30 | 31 | 32) || battery;

    let ram_mib = read("/proc/meminfo")
        .lines()
        .find(|l| l.starts_with("MemTotal:"))
        .and_then(|l| l.split_whitespace().nth(1))
        .and_then(|kb| kb.parse::<u64>().ok())
        .map(|kb| kb / 1024)
        .unwrap_or(0);

    let mut hw = Hardware {
        cpu,
        cpu_name: field("model name"),
        gpus,
        wifi,
        wifi_broadcom,
        bluetooth,
        laptop,
        ram_mib,
        uefi: Path::new("/sys/firmware/efi").exists(),
        disks: disks(),
        windows: WindowsReading::default(),
        simulated: false,
    };
    hw.normalize();
    hw
}

fn text(v: &Value, field: &str) -> String {
    v.get(field).and_then(|x| x.as_str()).unwrap_or("").trim().to_string()
}

// old lsblk gives "0"/"1", new one true/false
fn truthy(v: &Value, field: &str) -> bool {
    match v.get(field) {
        Some(Value::Bool(b)) => *b,
        Some(Value::String(s)) => s == "1",
        Some(Value::Number(n)) => n.as_u64() == Some(1),
        _ => false,
    }
}

fn mounted(v: &Value) -> bool {
    let own = v
        .get("mountpoints")
        .and_then(|m| m.as_array())
        .map(|a| a.iter().any(|x| x.as_str().is_some()))
        .unwrap_or(false);
    // also counts what is mounted "inside" (opened LUKS, LVM)
    own || v
        .get("children")
        .and_then(|c| c.as_array())
        .map(|c| c.iter().any(mounted))
        .unwrap_or(false)
}

fn disks() -> Vec<Disk> {
    let json = output(
        "lsblk",
        &[
            "-J",
            "-b",
            "-o",
            "NAME,PATH,TYPE,SIZE,FSTYPE,LABEL,PARTLABEL,PARTTYPE,PARTUUID,MOUNTPOINTS,MODEL,RM,RO,PTTYPE",
        ],
    );
    let Ok(v) = serde_json::from_str::<Value>(&json) else {
        return Vec::new();
    };
    let Some(list) = v.get("blockdevices").and_then(|b| b.as_array()) else {
        return Vec::new();
    };
    let mut res = Vec::new();
    for d in list {
        let name = text(d, "name");
        // out: zram, loop, CD readers and read-only disks
        if text(d, "type") != "disk" || name.starts_with("zram") || name.starts_with("loop") || truthy(d, "ro") {
            continue;
        }
        let mut disk = Disk {
            path: text(d, "path"),
            model: text(d, "model").replace('_', " "),
            sectors: read(format!("/sys/class/block/{name}/size")).parse().unwrap_or(0),
            table: text(d, "pttype"),
            removable: truthy(d, "rm"),
            in_use: mounted(d),
            partitions: Vec::new(),
            gib: None,
        };
        for p in d.get("children").and_then(|c| c.as_array()).into_iter().flatten() {
            if text(p, "type") != "part" {
                continue;
            }
            let pn = text(p, "name");
            disk.partitions.push(Partition {
                path: text(p, "path"),
                number: read(format!("/sys/class/block/{pn}/partition")).parse().unwrap_or(0),
                start: read(format!("/sys/class/block/{pn}/start")).parse().unwrap_or(0),
                sectors: read(format!("/sys/class/block/{pn}/size")).parse().unwrap_or(0),
                fstype: text(p, "fstype"),
                label: text(p, "label"),
                gpt_label: text(p, "partlabel"),
                gpt_type: text(p, "parttype"),
                partuuid: text(p, "partuuid"),
                mounted: mounted(p),
                start_mib: None,
                mib: None,
            });
        }
        res.push(disk);
    }
    res
}

/// glibc UTF-8 locales (the same ones locale.gen accepts).
pub fn locales() -> Vec<String> {
    let mut v: Vec<String> = read("/usr/share/i18n/SUPPORTED")
        .lines()
        .filter_map(|l| {
            let mut it = l.split_whitespace();
            let name = it.next()?;
            (it.next() == Some("UTF-8") && name.contains(".UTF-8")).then(|| name.to_string())
        })
        .collect();
    if v.is_empty() {
        v = ["es_GT.UTF-8", "es_MX.UTF-8", "es_ES.UTF-8", "en_US.UTF-8"]
            .map(String::from)
            .to_vec();
    }
    v
}

/// English name of the country of a glibc locale (`territory` line of /usr/share/i18n/locales/<name>).
pub fn locale_territory(locale: &str) -> Option<String> {
    let name = locale.split('.').next()?;
    let file = read(format!("/usr/share/i18n/locales/{name}"));
    file.lines().find_map(|l| {
        let l = l.trim();
        let rest = l.strip_prefix("territory")?.trim();
        Some(rest.trim_matches('"').to_string()).filter(|s| !s.is_empty())
    })
}

pub fn console_keymaps() -> Vec<String> {
    output("localectl", &["list-keymaps"])
        .lines()
        .map(String::from)
        .collect()
}

pub fn xkb_layouts() -> Vec<String> {
    output("localectl", &["list-x11-keymap-layouts"])
        .lines()
        .map(String::from)
        .collect()
}

pub fn timezones() -> Vec<String> {
    let v: Vec<String> = output("timedatectl", &["list-timezones"])
        .lines()
        .map(String::from)
        .collect();
    if v.is_empty() {
        return ["America/Guatemala", "America/Mexico_City", "Europe/Madrid", "UTC"]
            .map(String::from)
            .to_vec();
    }
    v
}

pub fn current_timezone() -> String {
    output("timedatectl", &["show", "-p", "Timezone", "--value"])
        .trim()
        .to_string()
}

/// Time zone by IP (the geolocation service Calamares uses). Read only; 4 s at most.
pub fn timezone_by_ip() -> Option<String> {
    let r = output(
        "curl",
        &["-fsS", "--max-time", "4", "https://geoip.kde.org/v1/calamares"],
    );
    let v: Value = serde_json::from_str(&r).ok()?;
    let z = v.get("time_zone")?.as_str()?.to_string();
    (!z.is_empty()).then_some(z)
}

#[derive(Debug, Clone)]
pub struct WifiNetwork {
    pub ssid: String,
    pub signal: u8,
    pub secured: bool,
    pub connected: bool,
}

#[derive(Debug, Clone, Default)]
pub struct NetworkState {
    pub wired: bool,
    pub wifi: Option<String>,
}

pub fn network_state() -> NetworkState {
    let mut e = NetworkState::default();
    for l in output("nmcli", &["-t", "-f", "TYPE,STATE,CONNECTION", "device"]).lines() {
        let c: Vec<&str> = l.splitn(3, ':').collect();
        if c.len() == 3 && c[1].starts_with("connected") {
            match c[0] {
                "ethernet" => e.wired = true,
                "wifi" => e.wifi = Some(c[2].to_string()),
                _ => {}
            }
        }
    }
    e
}

/// Network list. Without `scan` it does not ask for a new one (--rescan no: changes nothing); the real installation scans.
pub fn wifi_networks(scan: bool) -> Vec<WifiNetwork> {
    let mut v: Vec<WifiNetwork> = Vec::new();
    let out = output(
        "nmcli",
        &[
            "-t",
            "-f",
            "IN-USE,SSID,SIGNAL,SECURITY",
            "device",
            "wifi",
            "list",
            "--rescan",
            if scan { "yes" } else { "no" },
        ],
    );
    for l in out.lines() {
        // nmcli -t escapes ':' in the name as '\:'
        let l = l.replace("\\:", "\u{1}");
        let c: Vec<String> = l.split(':').map(|x| x.replace('\u{1}', ":")).collect();
        if c.len() < 4 || c[1].is_empty() {
            continue;
        }
        let net = WifiNetwork {
            ssid: c[1].clone(),
            signal: c[2].parse().unwrap_or(0),
            secured: !c[3].is_empty() && c[3] != "--",
            connected: c[0] == "*",
        };
        // the same network on 2.4 and 5 GHz shows twice: keep the best signal
        match v.iter_mut().find(|x| x.ssid == net.ssid) {
            Some(x) => {
                x.connected |= net.connected;
                x.signal = x.signal.max(net.signal);
            }
            None => v.push(net),
        }
    }
    v.sort_by(|a, b| b.connected.cmp(&a.connected).then(b.signal.cmp(&a.signal)));
    v
}

/// Connects to a Wi-Fi network (only the real installation does it). NetworkManager saves it and the plan copies it to the
/// new system. The error is NetworkManager's own text.
pub fn connect_wifi(ssid: &str, password: &str) -> Result<(), String> {
    let mut c = Command::new("nmcli");
    c.args(["--wait", "30", "device", "wifi", "connect", ssid]);
    if !password.is_empty() {
        c.args(["password", password]);
    }
    let o = c.output().map_err(|e| e.to_string())?;
    if o.status.success() {
        return Ok(());
    }
    // a wrong password leaves the network saved: it would be tried again, and copied
    let _ = Command::new("nmcli").args(["connection", "delete", "id", ssid]).output();
    Err(String::from_utf8_lossy(&o.stderr).trim().replace('\n', " "))
}

/// Puts the chosen keyboard in the console right away (only the real installation), so what is typed, the password
/// above all, is what the new system will read.
pub fn load_keymap(keymap: &str) -> bool {
    Command::new("loadkeys").args(["-q", keymap]).output().is_ok_and(|o| o.status.success())
}

/// True when running from the Wabi live USB (the real installation requires it).
pub fn on_live_usb() -> bool {
    Path::new("/run/archiso").is_dir() // Wabi's or Arch's: both are made with archiso
}

/// Is this running as root? (the owner of our own process)
pub fn is_root() -> bool {
    use std::os::unix::fs::MetadataExt;
    std::fs::metadata("/proc/self").is_ok_and(|m| m.uid() == 0)
}
