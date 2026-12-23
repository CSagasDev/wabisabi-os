// Wabi installer · full-screen interface (ratatui). Numbered steps, Esc = back, validation
// on each step and a summary before "install". In simulation "install" only builds the plan.

use crate::answers::{self, Answers, DiskMode, Problem, BROWSERS};
use crate::disk::{self, Target};
use crate::i18n::I18n;
use crate::locale::{self, Entry};
use crate::packages::Packages;
use crate::plan;
use crate::system::{self, Hardware, NetworkState, WifiNetwork};
use ratatui::crossterm::event::{self, Event, KeyCode, KeyEventKind, KeyModifiers};
use ratatui::layout::{Constraint, Layout, Rect};
use ratatui::style::{Color, Modifier, Style};
use ratatui::text::{Line, Span, Text};
use ratatui::widgets::{Block, Clear, Paragraph, Wrap};
use ratatui::Frame;
use std::sync::mpsc::{self, Receiver};
use std::time::Duration;

const STEPS: usize = 6;
const ACCENT: Color = Color::Cyan;
const RED: Color = Color::Rgb(255, 85, 85);
const AMBER: Color = Color::Rgb(255, 184, 76);

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
enum Id {
    Language,
    Keyboard,
    KeyboardTest,
    Wifi,
    WifiPassword,
    DiskMode,
    DiskDisk,
    DiskPartition,
    DiskSize,
    UserName,
    Password,
    Password2,
    NoPassword,
    Encrypt,
    Timezone,
    Hostname,
    Brave,
    Firefox,
    Chrome,
    Hibernate,
    Next,
}

#[derive(PartialEq)]
enum Screen {
    Steps,
    Summary,
    Plan,
}

struct PickItem {
    label: String,
    value: String,
    enabled: bool,
}

struct Picker {
    id: Id,
    title: String,
    items: Vec<PickItem>,
    filter: String,
    cursor: usize,
}

impl Picker {
    fn visible(&self) -> Vec<usize> {
        let f = self.filter.to_lowercase();
        (0..self.items.len())
            .filter(|&i| f.is_empty() || self.items[i].label.to_lowercase().contains(&f))
            .collect()
    }
}

/// Fallback when the chosen place is not writable: a file with an unpredictable name, mode 600 and
/// created with O_EXCL (it never follows or overwrites an existing file or link), in $XDG_RUNTIME_DIR
/// (private to the user) or, if there is none, in the temporary folder.
fn save_private_copy(text: &str) -> std::io::Result<std::path::PathBuf> {
    use std::io::{Read, Write};
    use std::os::unix::fs::OpenOptionsExt;
    let dir = std::env::var_os("XDG_RUNTIME_DIR")
        .map(std::path::PathBuf::from)
        .filter(|d| d.is_dir())
        .unwrap_or_else(std::env::temp_dir);
    let mut last = std::io::Error::other("no free name");
    for _ in 0..8 {
        let mut bytes = [0u8; 8];
        std::fs::File::open("/dev/urandom")?.read_exact(&mut bytes)?;
        let name = format!("wabi-install-plan-{:016x}.sh", u64::from_le_bytes(bytes));
        let path = dir.join(name);
        match std::fs::OpenOptions::new().write(true).create_new(true).mode(0o600).open(&path) {
            Ok(mut f) => {
                f.write_all(text.as_bytes())?;
                return Ok(path);
            }
            Err(e) if e.kind() == std::io::ErrorKind::AlreadyExists => last = e,
            Err(e) => return Err(e),
        }
    }
    Err(last)
}

/// What the interface leaves ready for a real installation: main.rs runs it once the screen is given back.
pub struct Ready {
    pub plan: String,
    pub password: String,
    pub language: String,
}

pub struct App {
    real: bool,
    go: bool,
    /// keyboard already put in the console (real installation)
    keymap: String,
    wifi_rx: Option<Receiver<Result<(), String>>>,
    t: I18n,
    hw: Hardware,
    pk: Packages,
    a: Answers,
    out: std::path::PathBuf,
    step: usize,
    screen: Screen,
    focus: usize,
    picker: Option<Picker>,
    langs: Vec<Entry>,
    kbds: Vec<Entry>,
    zones: Vec<String>,
    password2: String,
    kbd_test: String,
    kbd_touched: bool,
    tz_touched: bool,
    tz_rx: Option<Receiver<Option<String>>>,
    tz_status: String,
    net: NetworkState,
    wifis: Vec<WifiNetwork>,
    message: Option<(String, Color)>,
    typed_confirm: String,
    plan_text: String,
    plan_path: String,
    plan_scroll: u16,
    quit_asked: bool,
    done: bool,
}

impl App {
    pub fn new(hw: Hardware, pk: Packages, mut a: Answers, out: std::path::PathBuf, real: bool) -> App {
        let t = I18n::new(&a.ui_language());
        let zones = system::timezones();
        if a.software.browsers.is_empty() {
            a.software.browsers.push("brave".into());
        }
        let current = system::current_timezone();
        if !current.is_empty() && a.system.timezone == "UTC" {
            a.system.timezone = current;
        }
        // a disk that already has something: what comes chosen is the free space, never erasing it all
        if a.disk.disk.is_empty() && hw.disks.iter().any(|d| !d.in_use && !d.removable && !d.partitions.is_empty()) {
            a.disk.mode = DiskMode::FreeSpace;
        }
        // with a single disk there is nothing to choose
        let mut usable = hw.disks.iter().filter(|d| !d.in_use && !d.removable);
        if let (true, Some(d), None) = (a.disk.disk.is_empty(), usable.next(), usable.next()) {
            a.disk.disk = d.path.clone();
        }
        let net = system::network_state();
        App {
            real,
            go: false,
            keymap: String::new(),
            wifi_rx: None,
            t,
            net,
            hw,
            pk,
            a,
            out,
            step: 0,
            screen: Screen::Steps,
            focus: 0,
            picker: None,
            langs: locale::languages(),
            kbds: locale::keyboards(),
            zones,
            password2: String::new(),
            kbd_test: String::new(),
            kbd_touched: false,
            tz_touched: false,
            tz_rx: None,
            tz_status: String::new(),
            wifis: Vec::new(),
            message: None,
            typed_confirm: String::new(),
            plan_text: String::new(),
            plan_path: String::new(),
            plan_scroll: 0,
            quit_asked: false,
            done: false,
        }
    }

    // ------------------------------------------------------------------ rows of each step

    fn rows(&self) -> Vec<Id> {
        match self.step {
            0 => vec![Id::Language, Id::Keyboard, Id::KeyboardTest, Id::Next],
            1 => {
                let mut v = Vec::new();
                if self.hw.wifi {
                    v.push(Id::Wifi);
                    if self.wifi_needs_password() {
                        v.push(Id::WifiPassword);
                    }
                }
                v.push(Id::Next);
                v
            }
            2 => {
                let mut v = vec![Id::DiskMode];
                match self.a.disk.mode {
                    DiskMode::Reinstall => {}
                    DiskMode::WholeDisk => v.push(Id::DiskDisk),
                    DiskMode::FreeSpace => v.extend([Id::DiskDisk, Id::DiskPartition]),
                    DiskMode::Shrink => v.extend([Id::DiskDisk, Id::DiskPartition, Id::DiskSize]),
                }
                v.push(Id::Next);
                v
            }
            3 => {
                let mut v = vec![Id::UserName, Id::Password, Id::Password2, Id::NoPassword];
                if !self.reinstall_encrypted() {
                    v.push(Id::Encrypt);
                }
                v.push(Id::Next);
                v
            }
            4 => vec![Id::Timezone, Id::Hostname, Id::Next],
            _ => {
                let mut v = vec![Id::Brave, Id::Firefox, Id::Chrome];
                if self.hw.laptop {
                    v.push(Id::Hibernate);
                }
                v.push(Id::Next);
                v
            }
        }
    }

    fn reinstall_encrypted(&self) -> bool {
        self.a.disk.mode == DiskMode::Reinstall
            && matches!(
                answers::resolve_target(&self.a, &self.hw),
                Ok(Target::Reinstall { encrypted: true, .. })
            )
    }

    fn wifi_needs_password(&self) -> bool {
        self.wifis
            .iter()
            .any(|w| w.ssid == self.a.network.wifi_ssid && w.secured && !w.connected)
    }

    fn label(&self, id: Id) -> String {
        let k = match id {
            Id::Language => "lang.language",
            Id::Keyboard => "kbd.keyboard",
            Id::KeyboardTest => "kbd.test",
            Id::Wifi => "net.wifi",
            Id::WifiPassword => "net.password",
            Id::DiskMode => "disk.mode",
            Id::DiskDisk => "disk.disk",
            Id::DiskPartition => match self.a.disk.mode {
                DiskMode::Shrink => "disk.shrink_which",
                _ => "disk.where",
            },
            Id::DiskSize => "disk.size",
            Id::UserName => "user.name",
            Id::Password => "user.password",
            Id::Password2 => "user.password2",
            Id::NoPassword => "user.no_password",
            Id::Encrypt => "user.encrypt",
            Id::Timezone => "time.timezone",
            Id::Hostname => "time.hostname",
            Id::Brave => "sw.brave",
            Id::Firefox => "sw.firefox",
            Id::Chrome => "sw.chrome",
            Id::Hibernate => "sw.hibernate",
            Id::Next => return String::new(),
        };
        self.t.t(k)
    }

    fn mode_name(&self, m: DiskMode) -> String {
        self.t.t(match m {
            DiskMode::WholeDisk => "disk.mode.whole",
            DiskMode::FreeSpace => "disk.mode.free",
            DiskMode::Shrink => "disk.mode.shrink",
            DiskMode::Reinstall => "disk.mode.reinstall",
        })
    }

    fn value(&self, id: Id) -> String {
        let yes = |b: bool| if b { "[x]" } else { "[ ]" }.to_string();
        let find = |list: &[Entry], code: &str| {
            list.iter()
                .find(|e| e.code == code)
                .map(|e| e.line())
                .unwrap_or_else(|| code.to_string())
        };
        match id {
            Id::Language => find(&self.langs, &self.a.language),
            Id::Keyboard => find(&self.kbds, &self.a.keyboard),
            Id::KeyboardTest => self.kbd_test.clone(),
            Id::Wifi => {
                if self.a.network.wifi_ssid.is_empty() {
                    match (&self.net.wifi, self.net.wired) {
                        (Some(w), _) => self.t.tf("net.connected_to", &[w.as_str()]),
                        (None, true) => self.t.t("net.wired"),
                        _ => self.t.t("net.none_chosen"),
                    }
                } else {
                    self.a.network.wifi_ssid.clone()
                }
            }
            Id::WifiPassword => "•".repeat(self.a.network.wifi_password.chars().count()),
            Id::DiskMode => self.mode_name(self.a.disk.mode),
            Id::DiskDisk => match self.hw.disks.iter().find(|d| d.path == self.a.disk.disk) {
                Some(d) => format!("{}  {}  {}", d.path, d.model, disk::size_text(d.sectors)),
                None => self.t.t("common.choose"),
            },
            Id::DiskPartition => {
                if self.a.disk.mode == DiskMode::FreeSpace && self.a.disk.partition.is_empty() {
                    match self.a.disk.gap_start_mib {
                        Some(m) => self.t.tf("disk.gap_at", &[m.to_string()]),
                        None => self.t.t("disk.biggest_gap"),
                    }
                } else if self.a.disk.partition.is_empty() {
                    self.t.t("common.choose")
                } else {
                    self.a.disk.partition.clone()
                }
            }
            Id::DiskSize => format!("{} GiB", self.a.disk.size_gib),
            Id::UserName => self.a.user.name.clone(),
            Id::Password => "•".repeat(self.a.user.password.chars().count()),
            Id::Password2 => "•".repeat(self.password2.chars().count()),
            Id::NoPassword => yes(self.a.user.no_password_login),
            Id::Encrypt => yes(self.a.user.encrypt),
            Id::Timezone => format!("{}{}", self.a.system.timezone, self.tz_status),
            Id::Hostname => self.a.system.hostname.clone(),
            Id::Brave => yes(self.a.browser("brave")),
            Id::Firefox => yes(self.a.browser("firefox")),
            Id::Chrome => yes(self.a.browser("chrome")),
            Id::Hibernate => yes(self.a.software.hibernate),
            Id::Next => String::new(),
        }
    }

    fn is_text(id: Id) -> bool {
        matches!(
            id,
            Id::KeyboardTest | Id::WifiPassword | Id::UserName | Id::Password | Id::Password2 | Id::Hostname
        )
    }

    fn is_check(id: Id) -> bool {
        matches!(
            id,
            Id::NoPassword | Id::Encrypt | Id::Brave | Id::Firefox | Id::Chrome | Id::Hibernate
        )
    }

    // ------------------------------------------------------------------ problems of the step

    fn problems(&self, step: usize) -> Vec<String> {
        let n = step as u8 + 1;
        let mut v: Vec<Problem> = answers::validate(&self.a, &self.hw)
            .into_iter()
            .filter(|p| p.step == n)
            .collect();
        // fields the step has not filled in yet are not reported before it is the current one
        if n == 4 && self.a.user.password != self.password2 {
            v.push(Problem {
                step: 4,
                key: "val.password_mismatch",
                args: vec![],
            });
        }
        let mut out: Vec<String> = v.iter().map(|p| self.t.tf(p.key, &p.args)).collect();
        if n == 2 && self.wifi_needs_password() && self.a.network.wifi_password.is_empty() {
            out.push(self.t.t("val.wifi_password"));
        }
        out
    }

    // ------------------------------------------------------------------ actions

    fn open_picker(&mut self, id: Id) {
        let mut items: Vec<PickItem> = Vec::new();
        let (title, cursor_value): (String, String) = match id {
            Id::Language => {
                items = self
                    .langs
                    .iter()
                    .map(|e| PickItem {
                        label: e.line(),
                        value: e.code.clone(),
                        enabled: true,
                    })
                    .collect();
                (self.t.t("lang.pick"), self.a.language.clone())
            }
            Id::Keyboard => {
                items = self
                    .kbds
                    .iter()
                    .map(|e| PickItem {
                        label: e.line(),
                        value: e.code.clone(),
                        enabled: true,
                    })
                    .collect();
                (self.t.t("kbd.pick"), self.a.keyboard.clone())
            }
            Id::Timezone => {
                items = self
                    .zones
                    .iter()
                    .map(|z| PickItem {
                        label: z.clone(),
                        value: z.clone(),
                        enabled: true,
                    })
                    .collect();
                (self.t.t("time.pick"), self.a.system.timezone.clone())
            }
            Id::Wifi => {
                items.push(PickItem {
                    label: self.t.t("net.skip"),
                    value: String::new(),
                    enabled: true,
                });
                for w in &self.wifis {
                    let lock = if w.secured { "*" } else { " " }; // the console has no padlock
                    let on = if w.connected {
                        format!(" ({})", self.t.t("common.current"))
                    } else {
                        String::new()
                    };
                    items.push(PickItem {
                        label: format!("{lock} {}  {}%{on}", w.ssid, w.signal),
                        value: w.ssid.clone(),
                        enabled: true,
                    });
                }
                (self.t.t("net.pick"), self.a.network.wifi_ssid.clone())
            }
            Id::DiskMode => {
                let has_wabi = disk::find_wabi(&self.hw).is_some();
                for m in [
                    DiskMode::WholeDisk,
                    DiskMode::FreeSpace,
                    DiskMode::Shrink,
                    DiskMode::Reinstall,
                ] {
                    let enabled = m != DiskMode::Reinstall || has_wabi;
                    let mut label = self.mode_name(m);
                    if !enabled {
                        label = format!("{label}  ({})", self.t.t("disk.mode.reinstall_none"));
                    }
                    items.push(PickItem {
                        label,
                        value: format!("{m:?}"),
                        enabled,
                    });
                }
                (self.t.t("disk.mode"), format!("{:?}", self.a.disk.mode))
            }
            Id::DiskDisk => {
                for d in &self.hw.disks {
                    let mut label = format!("{}  {}  {}", d.path, d.model, disk::size_text(d.sectors));
                    let mut enabled = true;
                    if d.in_use {
                        label.push_str(&format!("  ({})", self.t.t("disk.in_use_short")));
                        enabled = false;
                    } else if d.removable {
                        label.push_str(&format!("  ({})", self.t.t("disk.removable")));
                    }
                    items.push(PickItem {
                        label,
                        value: d.path.clone(),
                        enabled,
                    });
                }
                (self.t.t("disk.disk"), self.a.disk.disk.clone())
            }
            Id::DiskPartition => {
                let min = disk::minimum_sectors(self.a.software.hibernate, self.hw.ram_mib);
                if let Some(d) = self.hw.disks.iter().find(|d| d.path == self.a.disk.disk) {
                    if self.a.disk.mode == DiskMode::FreeSpace {
                        for g in disk::gaps(d) {
                            let enabled = g.sectors() >= min;
                            items.push(PickItem {
                                label: self.t.tf(
                                    "disk.gap_item",
                                    &[disk::size_text(g.sectors()), (g.start / disk::MIB).to_string()],
                                ),
                                value: format!("gap:{}", g.start / disk::MIB),
                                enabled,
                            });
                        }
                    }
                    for p in &d.partitions {
                        let why = if self.a.disk.mode == DiskMode::Shrink {
                            disk::why_not_shrink(p, min)
                        } else {
                            disk::why_not_reuse(d, p, min)
                        };
                        let mut label = format!(
                            "{}  {}  {}",
                            p.path,
                            if p.fstype.is_empty() { "?" } else { &p.fstype },
                            disk::size_text(p.sectors)
                        );
                        if !p.label.is_empty() {
                            label.push_str(&format!("  {}", p.label));
                        }
                        if let Some(k) = why {
                            label.push_str(&format!("  — {}", self.t.t(k)));
                        } else if self.a.disk.mode == DiskMode::FreeSpace {
                            label.push_str(&format!("  — {}", self.t.t("disk.will_erase")));
                        }
                        items.push(PickItem {
                            label,
                            value: format!("part:{}", p.path),
                            enabled: why.is_none(),
                        });
                    }
                }
                (
                    self.t.t(if self.a.disk.mode == DiskMode::Shrink {
                        "disk.shrink_which"
                    } else {
                        "disk.where"
                    }),
                    String::new(),
                )
            }
            _ => return,
        };
        let cursor = items.iter().position(|i| i.value == cursor_value).unwrap_or(0);
        self.picker = Some(Picker {
            id,
            title,
            items,
            filter: String::new(),
            cursor,
        });
    }

    fn apply_pick(&mut self, id: Id, value: String) {
        match id {
            Id::Language => {
                self.a.language = value.clone();
                self.t.set_language(&self.a.ui_language());
                if !self.kbd_touched {
                    self.a.keyboard = locale::default_keyboard_for(&value).to_string();
                    self.a.xkb_layout.clear();
                }
            }
            Id::Keyboard => {
                self.a.keyboard = value;
                self.a.xkb_layout.clear();
                self.kbd_touched = true;
            }
            Id::Timezone => {
                self.a.system.timezone = value;
                self.tz_touched = true;
                self.tz_status.clear();
            }
            Id::Wifi => {
                self.a.network.wifi_ssid = value;
                self.a.network.wifi_password.clear();
            }
            Id::DiskMode => {
                let m = match value.as_str() {
                    "FreeSpace" => DiskMode::FreeSpace,
                    "Shrink" => DiskMode::Shrink,
                    "Reinstall" => DiskMode::Reinstall,
                    _ => DiskMode::WholeDisk,
                };
                if m != self.a.disk.mode {
                    self.a.disk.mode = m;
                    self.a.disk.partition.clear();
                    self.a.disk.gap_start_mib = None;
                    if m == DiskMode::Shrink && self.a.disk.size_gib == 0 {
                        self.a.disk.size_gib = 60;
                    }
                    if m == DiskMode::Reinstall {
                        if let Some((d, ..)) = disk::find_wabi(&self.hw) {
                            self.a.disk.disk = d.path.clone();
                        }
                    }
                }
            }
            Id::DiskDisk => {
                if self.a.disk.disk != value {
                    self.a.disk.disk = value;
                    self.a.disk.partition.clear();
                    self.a.disk.gap_start_mib = None;
                }
            }
            Id::DiskPartition => {
                if let Some(m) = value.strip_prefix("gap:") {
                    self.a.disk.partition.clear();
                    self.a.disk.gap_start_mib = m.parse().ok();
                } else if let Some(p) = value.strip_prefix("part:") {
                    self.a.disk.partition = p.to_string();
                    self.a.disk.gap_start_mib = None;
                }
            }
            _ => {}
        }
    }

    fn toggle(&mut self, id: Id) {
        let flip_browser = |a: &mut Answers, name: &str| {
            if a.browser(name) {
                a.software.browsers.retain(|b| b != name);
            } else {
                a.software.browsers.push(name.to_string());
                a.software
                    .browsers
                    .sort_by_key(|b| BROWSERS.iter().position(|x| x == b));
            }
        };
        match id {
            Id::NoPassword => self.a.user.no_password_login = !self.a.user.no_password_login,
            Id::Encrypt => self.a.user.encrypt = !self.a.user.encrypt,
            Id::Brave => flip_browser(&mut self.a, "brave"),
            Id::Firefox => flip_browser(&mut self.a, "firefox"),
            Id::Chrome => flip_browser(&mut self.a, "chrome"),
            Id::Hibernate => self.a.software.hibernate = !self.a.software.hibernate,
            _ => {}
        }
    }

    fn text_mut(&mut self, id: Id) -> Option<&mut String> {
        match id {
            Id::KeyboardTest => Some(&mut self.kbd_test),
            Id::WifiPassword => Some(&mut self.a.network.wifi_password),
            Id::UserName => Some(&mut self.a.user.name),
            Id::Password => Some(&mut self.a.user.password),
            Id::Password2 => Some(&mut self.password2),
            Id::Hostname => Some(&mut self.a.system.hostname),
            _ => None,
        }
    }

    fn enter_step(&mut self, step: usize) {
        self.step = step;
        self.focus = 0;
        self.message = None;
        match step {
            1 => {
                self.net = system::network_state();
                self.wifis = system::wifi_networks(self.real);
            }
            4 if self.tz_rx.is_none() && !self.tz_touched => {
                let (tx, rx) = mpsc::channel();
                std::thread::spawn(move || {
                    let _ = tx.send(system::timezone_by_ip());
                });
                self.tz_rx = Some(rx);
                self.tz_status = format!("  ({})", self.t.t("time.detecting"));
            }
            _ => {}
        }
    }

    fn next(&mut self) {
        let problems = self.problems(self.step);
        if let Some(p) = problems.first() {
            self.message = Some((p.clone(), RED));
            return;
        }
        if self.real && self.step == 1 && !self.network_ready() {
            return;
        }
        if self.step + 1 < STEPS {
            self.enter_step(self.step + 1);
        } else {
            self.screen = Screen::Summary;
            self.typed_confirm.clear();
            self.message = None;
        }
    }

    /// Real installation, leaving the network step: connects to the chosen Wi-Fi in the background (poll_background goes on
    /// to the next step when it is done). Everything is downloaded, so without a network there is no going on.
    fn network_ready(&mut self) -> bool {
        if self.wifi_rx.is_some() {
            return false; // still connecting
        }
        let ssid = self.a.network.wifi_ssid.clone();
        if ssid.is_empty() || self.net.wifi.as_deref() == Some(&ssid) {
            let online = self.net.wired || self.net.wifi.is_some();
            if !online {
                self.message = Some((self.t.t("net.needed"), RED));
            }
            return online;
        }
        let password = self.a.network.wifi_password.clone();
        let (tx, rx) = mpsc::channel();
        self.message = Some((self.t.tf("net.connecting", std::slice::from_ref(&ssid)), AMBER));
        std::thread::spawn(move || {
            let _ = tx.send(system::connect_wifi(&ssid, &password));
        });
        self.wifi_rx = Some(rx);
        false
    }

    fn back(&mut self) {
        match self.screen {
            Screen::Plan => self.screen = Screen::Summary,
            Screen::Summary => self.screen = Screen::Steps,
            Screen::Steps if self.step > 0 => self.enter_step(self.step - 1),
            Screen::Steps => {}
        }
        self.message = None;
    }

    fn target(&self) -> Option<Target> {
        answers::resolve_target(&self.a, &self.hw).ok()
    }

    /// What must be typed to confirm a destructive operation: the disk name (nvme0n1).
    fn confirm_word(&self) -> Option<String> {
        let t = self.target()?;
        t.destructive()
            .then(|| t.disk().trim_start_matches("/dev/").to_string())
    }

    fn make_plan(&mut self) {
        if let Some(w) = self.confirm_word() {
            if self.typed_confirm.trim() != w {
                self.message = Some((self.t.tf("sum.type_to_confirm", &[w]), RED));
                return;
            }
            self.a.confirm = true;
        }
        match plan::build(&self.a, &self.hw, &self.pk, &self.t) {
            Ok(p) if self.real => {
                self.plan_text = p.render();
                self.go = true;
                self.done = true;
            }
            Ok(p) => {
                self.plan_text = p.render();
                let saved = std::fs::write(&self.out, &self.plan_text)
                    .map(|_| self.out.clone())
                    .or_else(|_| save_private_copy(&self.plan_text));
                self.plan_path = match saved {
                    Ok(p) => p.display().to_string(),
                    Err(e) => format!("({e})"),
                };
                self.plan_scroll = 0;
                self.screen = Screen::Plan;
            }
            Err(errors) => self.message = Some((errors.join(" · "), RED)),
        }
    }

    // ------------------------------------------------------------------ events

    pub fn run(mut self) -> std::io::Result<Option<Ready>> {
        let mut terminal = ratatui::init();
        let result = (|| -> std::io::Result<()> {
            while !self.done {
                self.poll_background();
                terminal.draw(|f| self.draw(f))?;
                if event::poll(Duration::from_millis(120))? {
                    if let Event::Key(k) = event::read()? {
                        if k.kind == KeyEventKind::Press {
                            self.on_key(k.code, k.modifiers);
                        }
                    }
                }
            }
            Ok(())
        })();
        ratatui::restore();
        result.map(|()| {
            self.go.then(|| Ready {
                language: self.a.ui_language(),
                password: std::mem::take(&mut self.a.user.password),
                plan: std::mem::take(&mut self.plan_text),
            })
        })
    }

    fn poll_background(&mut self) {
        if self.real && self.keymap != self.a.keyboard {
            self.keymap = self.a.keyboard.clone();
            if !system::load_keymap(&self.keymap) {
                self.message = Some((self.t.tf("kbd.not_loaded", std::slice::from_ref(&self.keymap)), RED));
            }
        }
        if let Some(res) = self.wifi_rx.as_ref().and_then(|rx| rx.try_recv().ok()) {
            self.wifi_rx = None;
            match res {
                Ok(()) => {
                    self.net = system::network_state();
                    if self.step == 1 {
                        self.enter_step(2);
                    }
                }
                Err(e) => self.message = Some((self.t.tf("net.failed", &[self.a.network.wifi_ssid.clone(), e]), RED)),
            }
        }
        if let Some(rx) = &self.tz_rx {
            if let Ok(res) = rx.try_recv() {
                self.tz_status.clear();
                if let Some(z) = res {
                    if !self.tz_touched && self.zones.contains(&z) {
                        self.a.system.timezone = z;
                        self.tz_status = format!("  ({})", self.t.t("time.by_ip"));
                    }
                }
            }
        }
    }

    fn on_key(&mut self, code: KeyCode, mods: KeyModifiers) {
        if mods.contains(KeyModifiers::CONTROL) && code == KeyCode::Char('c') {
            if self.quit_asked {
                self.done = true;
            } else {
                self.quit_asked = true;
                self.message = Some((self.t.t("ui.quit_again"), AMBER));
            }
            return;
        }
        self.quit_asked = false;
        if self.picker.is_some() {
            self.on_picker_key(code);
            return;
        }
        match self.screen {
            Screen::Steps => self.on_step_key(code),
            Screen::Summary => match code {
                KeyCode::Esc => self.back(),
                KeyCode::Enter => self.make_plan(),
                KeyCode::Char(c) if self.confirm_word().is_some() => self.typed_confirm.push(c),
                KeyCode::Backspace => {
                    self.typed_confirm.pop();
                }
                _ => {}
            },
            Screen::Plan => match code {
                KeyCode::Esc => self.back(),
                KeyCode::Up => self.plan_scroll = self.plan_scroll.saturating_sub(1),
                KeyCode::Down => self.plan_scroll += 1,
                KeyCode::PageUp => self.plan_scroll = self.plan_scroll.saturating_sub(15),
                KeyCode::PageDown => self.plan_scroll += 15,
                KeyCode::Home => self.plan_scroll = 0,
                KeyCode::Char('q') | KeyCode::Enter => self.done = true,
                _ => {}
            },
        }
    }

    fn on_picker_key(&mut self, code: KeyCode) {
        let Some(p) = self.picker.as_mut() else { return };
        let vis = p.visible();
        let pos = vis.iter().position(|&i| i == p.cursor).unwrap_or(0);
        match code {
            KeyCode::Esc => self.picker = None,
            KeyCode::Up => {
                if pos > 0 {
                    p.cursor = vis[pos - 1];
                }
            }
            KeyCode::Down => {
                if pos + 1 < vis.len() {
                    p.cursor = vis[pos + 1];
                }
            }
            KeyCode::PageUp => p.cursor = vis[pos.saturating_sub(10)],
            KeyCode::PageDown if !vis.is_empty() => p.cursor = vis[(pos + 10).min(vis.len() - 1)],
            KeyCode::Home if !vis.is_empty() => p.cursor = vis[0],
            KeyCode::End if !vis.is_empty() => p.cursor = vis[vis.len() - 1],
            KeyCode::Backspace => {
                p.filter.pop();
                if let Some(&f) = p.visible().first() {
                    p.cursor = f;
                }
            }
            KeyCode::Char(c) => {
                p.filter.push(c);
                if let Some(&f) = p.visible().first() {
                    p.cursor = f;
                }
            }
            KeyCode::Enter => {
                if let Some(item) = p.items.get(p.cursor).filter(|_| vis.contains(&p.cursor)) {
                    if item.enabled {
                        let (id, value) = (p.id, item.value.clone());
                        self.picker = None;
                        self.apply_pick(id, value);
                    } else {
                        self.message = Some((self.t.t("ui.not_available"), AMBER));
                    }
                }
            }
            _ => {}
        }
    }

    fn on_step_key(&mut self, code: KeyCode) {
        let rows = self.rows();
        if self.focus >= rows.len() {
            self.focus = rows.len() - 1;
        }
        let id = rows[self.focus];
        self.message = None;
        match code {
            KeyCode::Esc => self.back(),
            KeyCode::Down | KeyCode::Tab => self.focus = (self.focus + 1).min(rows.len() - 1),
            KeyCode::Up | KeyCode::BackTab => self.focus = self.focus.saturating_sub(1),
            KeyCode::Left if id == Id::DiskSize => self.adjust_size(-1),
            KeyCode::Right if id == Id::DiskSize => self.adjust_size(1),
            KeyCode::PageDown if id == Id::DiskSize => self.adjust_size(-10),
            KeyCode::PageUp if id == Id::DiskSize => self.adjust_size(10),
            KeyCode::Enter => match id {
                Id::Next => self.next(),
                _ if Self::is_check(id) => self.toggle(id),
                _ if Self::is_text(id) => self.focus = (self.focus + 1).min(rows.len() - 1),
                _ => self.open_picker(id),
            },
            KeyCode::Char(' ') if Self::is_check(id) => self.toggle(id),
            KeyCode::Char(c) if Self::is_text(id) => {
                if let Some(s) = self.text_mut(id) {
                    s.push(c);
                }
            }
            KeyCode::Backspace if Self::is_text(id) => {
                if let Some(s) = self.text_mut(id) {
                    s.pop();
                }
            }
            _ => {}
        }
    }

    fn adjust_size(&mut self, delta: i64) {
        let max = self
            .hw
            .disks
            .iter()
            .find(|d| d.path == self.a.disk.disk)
            .and_then(|d| d.partitions.iter().find(|p| p.path == self.a.disk.partition))
            .map(|p| (p.sectors / disk::GIB).saturating_sub(disk::SHRINK_MARGIN_GIB))
            .unwrap_or(2000) as i64;
        let min = (disk::minimum_sectors(self.a.software.hibernate, self.hw.ram_mib) / disk::GIB) as i64;
        let v = (self.a.disk.size_gib as i64 + delta).clamp(min.min(max), max.max(min));
        self.a.disk.size_gib = v as u64;
    }

    // ------------------------------------------------------------------ drawing

    fn draw(&self, f: &mut Frame) {
        let area = f.area();
        let width = area.width.min(110);
        let area = Rect {
            x: area.x + (area.width - width) / 2,
            width,
            ..area
        };
        let [head, body, foot] =
            Layout::vertical([Constraint::Length(4), Constraint::Min(5), Constraint::Length(2)]).areas(area);
        self.draw_header(f, head);
        match self.screen {
            Screen::Steps => self.draw_step(f, body),
            Screen::Summary => self.draw_summary(f, body),
            Screen::Plan => self.draw_plan(f, body),
        }
        self.draw_footer(f, foot);
        if let Some(p) = &self.picker {
            self.draw_picker(f, area, p);
        }
    }

    fn draw_header(&self, f: &mut Frame, area: Rect) {
        let bold = Style::new().add_modifier(Modifier::BOLD);
        let (title, n) = match self.screen {
            Screen::Steps => (self.t.t(&format!("step.{}", self.step + 1)), self.step + 1),
            Screen::Summary => (self.t.t("sum.title"), STEPS),
            Screen::Plan => (self.t.t("plan.title"), STEPS),
        };
        let mut dots = Vec::new();
        for i in 1..=STEPS {
            let st = if self.screen != Screen::Steps || i < n {
                Style::new().fg(ACCENT)
            } else if i == n {
                Style::new().fg(ACCENT).add_modifier(Modifier::BOLD)
            } else {
                Style::new().fg(Color::DarkGray)
            };
            dots.push(Span::styled(
                if i == n && self.screen == Screen::Steps {
                    format!("({i}) ")
                } else {
                    format!(" {i}  ")
                },
                st,
            ));
        }
        let lines = vec![
            Line::from(vec![
                Span::styled(
                    " WabiSabi OS ",
                    Style::new().fg(Color::Black).bg(ACCENT).add_modifier(Modifier::BOLD),
                ),
                Span::raw("  "),
                Span::styled(format!("{} {}", self.t.t("ui.installer"), plan::version_name()), bold),
                Span::raw("   "),
                Span::styled(
                    format!(" {} ", self.t.t(if self.real { "ui.real" } else { "ui.simulation" })),
                    Style::new().fg(Color::Black).bg(if self.real { RED } else { AMBER }),
                ),
            ]),
            Line::from(dots),
            Line::from(Span::styled(format!("{n}/{STEPS} · {title}"), bold.fg(ACCENT))),
        ];
        f.render_widget(Paragraph::new(lines), area);
    }

    fn draw_footer(&self, f: &mut Frame, area: Rect) {
        let mut lines = Vec::new();
        if let Some((m, c)) = &self.message {
            lines.push(Line::from(Span::styled(
                m.clone(),
                Style::new().fg(*c).add_modifier(Modifier::BOLD),
            )));
        } else {
            lines.push(Line::raw(""));
        }
        let help = match self.screen {
            Screen::Steps => "ui.help.steps",
            Screen::Summary => "ui.help.summary",
            Screen::Plan => "ui.help.plan",
        };
        lines.push(Line::from(Span::styled(
            self.t.t(help),
            Style::new().fg(Color::Gray),
        )));
        f.render_widget(Paragraph::new(lines).wrap(Wrap { trim: true }), area);
    }

    fn draw_step(&self, f: &mut Frame, area: Rect) {
        let rows = self.rows();
        let dim = Style::new().fg(Color::Gray); // the console's dark gray cannot be read
        let mut lines: Vec<Line> = Vec::new();
        // intro of the step
        lines.push(Line::from(Span::styled(
            self.t.t(&format!("step.{}.intro", self.step + 1)),
            dim,
        )));
        lines.push(Line::raw(""));
        // label column as wide as the longest label of the step (so nothing runs into its value)
        let label_width = rows
            .iter()
            .map(|id| self.label(*id).chars().count())
            .max()
            .unwrap_or(0)
            .clamp(16, 60)
            + 2;
        for (i, id) in rows.iter().enumerate() {
            let focused = i == self.focus;
            if *id == Id::Next {
                let style = if focused {
                    Style::new().fg(Color::Black).bg(ACCENT).add_modifier(Modifier::BOLD)
                } else {
                    Style::new().fg(ACCENT)
                };
                lines.push(Line::raw(""));
                let key = if self.step + 1 == STEPS {
                    "ui.review"
                } else {
                    "ui.continue"
                };
                lines.push(Line::from(Span::styled(format!(" {} ▸ ", self.t.t(key)), style)));
                continue;
            }
            let marker = if focused { "▸ " } else { "  " };
            let label_style = if focused {
                Style::new().fg(ACCENT).add_modifier(Modifier::BOLD)
            } else {
                Style::new()
            };
            let mut value = self.value(*id);
            if focused && Self::is_text(*id) {
                value.push('_');
            }
            let mut value_style = if value.is_empty() || value == self.t.t("common.choose") {
                dim
            } else {
                Style::new()
            };
            if focused && !Self::is_text(*id) {
                value_style = value_style.add_modifier(Modifier::BOLD);
            }
            let hint = if focused && !Self::is_text(*id) && !Self::is_check(*id) && *id != Id::DiskSize {
                "  ⏎"
            } else {
                ""
            };
            lines.push(Line::from(vec![
                Span::raw(marker),
                Span::styled(format!("{:<label_width$}", self.label(*id)), label_style),
                Span::styled(value, value_style),
                Span::styled(hint, dim),
            ]));
        }
        lines.push(Line::raw(""));
        lines.extend(self.step_extras());
        f.render_widget(Paragraph::new(Text::from(lines)).wrap(Wrap { trim: false }), area);
    }

    /// Information under the fields: what the user needs to decide well.
    fn step_extras(&self) -> Vec<Line<'static>> {
        let dim = Style::new().fg(Color::Gray); // the console's dark gray cannot be read
        let warn = Style::new().fg(AMBER);
        let bad = Style::new().fg(RED).add_modifier(Modifier::BOLD);
        let mut v: Vec<Line> = Vec::new();
        match self.step {
            0 => {
                v.push(Line::from(Span::styled(self.t.t("kbd.test_help"), dim)));
            }
            1 => {
                let n = &self.net;
                let state = match (&n.wifi, n.wired) {
                    (Some(w), _) => self.t.tf("net.connected_to", &[w.as_str()]),
                    (None, true) => self.t.t("net.wired"),
                    _ => self.t.t("net.offline"),
                };
                v.push(Line::from(vec![
                    Span::styled(format!("{}: ", self.t.t("net.state")), dim),
                    Span::raw(state),
                ]));
                if !self.hw.wifi {
                    v.push(Line::from(Span::styled(self.t.t("net.no_wifi"), dim)));
                }
                if self.real {
                    v.push(Line::from(Span::styled(self.t.t("net.real"), dim)));
                } else {
                    v.push(Line::from(Span::styled(self.t.t("net.optional"), dim)));
                    v.push(Line::from(Span::styled(self.t.t("net.simulated"), dim)));
                }
            }
            2 => v.extend(self.disk_extras()),
            3 => {
                if self.a.user.encrypt && !self.reinstall_encrypted() {
                    for key in ["user.encrypt_warn1", "user.encrypt_warn2", "user.encrypt_warn3"] {
                        v.push(Line::from(Span::styled(self.t.t(key), warn)));
                    }
                } else if self.reinstall_encrypted() {
                    v.push(Line::from(Span::styled(self.t.t("user.encrypt_reinstall"), warn)));
                } else {
                    v.push(Line::from(Span::styled(self.t.t("user.no_encrypt_warn"), warn)));
                }
                v.push(Line::from(Span::styled(self.t.t("user.admin_note"), dim)));
            }
            4 => v.push(Line::from(Span::styled(self.t.t("time.hostname_help"), dim))),
            _ => {
                let hw = &self.hw;
                v.push(Line::from(Span::styled(
                    self.t.t("hw.detected"),
                    Style::new().add_modifier(Modifier::BOLD),
                )));
                v.push(Line::from(format!(
                    "  CPU      {}",
                    if hw.cpu_name.is_empty() { "?" } else { &hw.cpu_name }
                )));
                let gpus: Vec<String> = hw
                    .gpus
                    .iter()
                    .map(|g| format!("{} ({}:{})", g.brand(), g.vendor, g.device))
                    .collect();
                v.push(Line::from(format!(
                    "  GPU      {}",
                    if gpus.is_empty() { "-".into() } else { gpus.join(", ") }
                )));
                let yn = |b: bool| self.t.t(if b { "common.yes" } else { "common.no" });
                v.push(Line::from(format!(
                    "  Wi-Fi    {}{}",
                    yn(hw.wifi),
                    if hw.wifi_broadcom { " (Broadcom)" } else { "" }
                )));
                v.push(Line::from(format!("  Bluetooth {}", yn(hw.bluetooth))));
                v.push(Line::from(format!("  {:<8} {}", self.t.t("hw.laptop"), yn(hw.laptop))));
                v.push(Line::from(format!("  RAM      {:.1} GiB", hw.ram_mib as f64 / 1024.0)));
                v.push(Line::from(format!("  UEFI     {}", yn(hw.uefi))));
                let (picked, _) = crate::packages::detected(&self.pk, hw);
                let names: Vec<&str> = picked.iter().map(|(l, _)| *l).collect();
                v.push(Line::from(Span::styled(
                    self.t.tf(
                        "hw.will_install",
                        &[if names.is_empty() {
                            "-".to_string()
                        } else {
                            names.join(" · ")
                        }],
                    ),
                    dim,
                )));
                v.push(Line::raw(""));
                v.push(Line::from(Span::styled(self.t.t("sw.browsers_help"), dim)));
                if hw.laptop {
                    v.push(Line::from(Span::styled(
                        self.t.tf(
                            "sw.hibernate_help",
                            &[format!("{:.0}", (hw.ram_mib as f64 / 1024.0).ceil())],
                        ),
                        warn,
                    )));
                } else {
                    v.push(Line::from(Span::styled(self.t.t("sw.hibernate_desktop"), dim)));
                }
            }
        }
        let problems = self.problems(self.step);
        if let Some(p) = problems.first() {
            v.push(Line::raw(""));
            v.push(Line::from(Span::styled(format!("✖ {p}"), bad)));
        }
        v
    }

    fn disk_extras(&self) -> Vec<Line<'static>> {
        let dim = Style::new().fg(Color::Gray); // the console's dark gray cannot be read
        let warn = Style::new().fg(AMBER);
        let mut v: Vec<Line> = Vec::new();
        v.push(Line::from(Span::styled(
            self.t.t(&format!("disk.help.{}", mode_key(self.a.disk.mode))),
            dim,
        )));
        if let Some((d, w)) = disk::find_windows(&self.hw) {
            v.push(Line::from(Span::styled(
                self.t.tf("disk.windows_found", &[w.path.clone(), d.path.clone()]),
                warn,
            )));
        }
        if let Some((d, ..)) = disk::find_wabi(&self.hw) {
            v.push(Line::from(Span::styled(
                self.t.tf("disk.wabi_found", std::slice::from_ref(&d.path)),
                dim,
            )));
        }
        if let Some(d) = self.hw.disks.iter().find(|d| d.path == self.a.disk.disk) {
            v.push(Line::raw(""));
            v.push(Line::from(Span::styled(
                self.t.tf("disk.layout", &[d.path.clone(), disk::size_text(d.sectors)]),
                Style::new().add_modifier(Modifier::BOLD),
            )));
            let mut parts: Vec<(u64, String)> = d
                .partitions
                .iter()
                .map(|p| {
                    (
                        p.start,
                        format!(
                            "  {:<14} {:>9}  {:<9} {}",
                            p.path,
                            disk::size_text(p.sectors),
                            p.fstype,
                            if p.label.is_empty() { &p.gpt_label } else { &p.label }
                        ),
                    )
                })
                .collect();
            for g in disk::gaps(d) {
                parts.push((
                    g.start,
                    format!(
                        "  {:<14} {:>9}  {}",
                        "·",
                        disk::size_text(g.sectors()),
                        self.t.t("disk.free")
                    ),
                ));
            }
            parts.sort_by_key(|p| p.0);
            for (_, l) in parts {
                v.push(Line::from(l));
            }
        }
        if let Some(t) = self.target() {
            v.push(Line::raw(""));
            v.push(Line::from(Span::styled(
                self.t.tf(
                    "disk.result",
                    &[
                        disk::size_text(t.space(&self.hw)),
                        disk::size_text(disk::minimum_sectors(self.a.software.hibernate, self.hw.ram_mib)),
                    ],
                ),
                dim,
            )));
            if t.destructive() {
                v.push(Line::from(Span::styled(
                    self.t.t("disk.destructive"),
                    Style::new().fg(RED).add_modifier(Modifier::BOLD),
                )));
            }
        }
        v
    }

    fn draw_summary(&self, f: &mut Frame, area: Rect) {
        let bold = Style::new().add_modifier(Modifier::BOLD);
        let dim = Style::new().fg(Color::Gray); // the console's dark gray cannot be read
        let a = &self.a;
        let mut v: Vec<Line> = Vec::new();
        let row = |k: &str, val: String| Line::from(vec![Span::styled(format!("{:<26}", k), dim), Span::raw(val)]);
        let lang = self
            .langs
            .iter()
            .find(|e| e.code == a.language)
            .map(|e| e.line())
            .unwrap_or_else(|| a.language.clone());
        let kbd = self
            .kbds
            .iter()
            .find(|e| e.code == a.keyboard)
            .map(|e| e.line())
            .unwrap_or_else(|| a.keyboard.clone());
        v.push(row(&self.t.t("lang.language"), lang));
        v.push(row(&self.t.t("kbd.keyboard"), kbd));
        v.push(row(
            &self.t.t("net.wifi"),
            if a.network.wifi_ssid.is_empty() {
                self.t.t("net.none_chosen")
            } else {
                a.network.wifi_ssid.clone()
            },
        ));
        let problems = answers::validate(a, &self.hw);
        match self.target() {
            Some(t) => {
                v.push(row(&self.t.t("disk.disk"), t.disk().to_string()));
                v.push(row(&self.t.t("sum.what"), self.target_text(&t)));
                v.push(row(
                    &self.t.t("sum.layout"),
                    self.t.tf("sum.layout_text", &[disk::EFI_GIB.to_string()]),
                ));
            }
            None => v.push(row(&self.t.t("disk.disk"), "?".into())),
        }
        let enc = match self.target() {
            Some(Target::Reinstall { encrypted, .. }) => encrypted,
            _ => a.user.encrypt,
        };
        v.push(row(
            &self.t.t("user.name"),
            format!("{} ({})", a.user.name, self.t.t("sum.admin")),
        ));
        v.push(row(
            &self.t.t("sum.encryption"),
            self.t.t(if enc { "sum.luks_yes" } else { "sum.luks_no" }),
        ));
        v.push(row(
            &self.t.t("sum.sign_in"),
            self.t.t(if a.user.no_password_login {
                "sum.no_password"
            } else {
                "sum.password"
            }),
        ));
        v.push(row(&self.t.t("time.timezone"), a.system.timezone.clone()));
        v.push(row(&self.t.t("time.hostname"), a.system.hostname.clone()));
        let names: Vec<String> = a
            .software
            .browsers
            .iter()
            .map(|b| self.t.t(&format!("sw.{b}")))
            .collect();
        v.push(row(
            &self.t.t("sum.browsers"),
            if names.is_empty() { "-".into() } else { names.join(", ") },
        ));
        v.push(row(
            &self.t.t("sw.hibernate"),
            self.t.t(if a.software.hibernate {
                "common.yes"
            } else {
                "common.no"
            }),
        ));
        v.push(row("zram", self.t.t("sum.zram")));
        if disk::find_windows(&self.hw).is_some() {
            v.push(row(&self.t.t("sum.windows"), self.t.t("sum.windows_text")));
        }
        v.push(Line::raw(""));
        if problems.is_empty() {
            if let Some(w) = self.confirm_word() {
                v.push(Line::from(Span::styled(
                    self.t.tf("sum.destructive", std::slice::from_ref(&w)),
                    Style::new().fg(RED).add_modifier(Modifier::BOLD),
                )));
                v.push(Line::from(vec![
                    Span::styled(format!("{}: ", self.t.t("sum.type_label")), bold),
                    Span::raw(format!("{}_", self.typed_confirm)),
                ]));
            } else {
                v.push(Line::from(Span::styled(
                    self.t.t("sum.ready"),
                    Style::new().fg(ACCENT).add_modifier(Modifier::BOLD),
                )));
            }
            v.push(Line::from(Span::styled(
                self.t.t(if self.real { "sum.real_note" } else { "sum.simulation_note" }),
                Style::new().fg(AMBER),
            )));
        } else {
            v.push(Line::from(Span::styled(
                self.t.t("sum.fix"),
                Style::new().fg(RED).add_modifier(Modifier::BOLD),
            )));
            for p in &problems {
                v.push(Line::from(Span::styled(
                    format!(
                        "  {}: {}",
                        self.t.tf("sum.step_n", &[p.step.to_string()]),
                        self.t.tf(p.key, &p.args)
                    ),
                    Style::new().fg(RED),
                )));
            }
        }
        f.render_widget(Paragraph::new(Text::from(v)).wrap(Wrap { trim: false }), area);
    }

    fn target_text(&self, t: &Target) -> String {
        let size = disk::size_text(t.space(&self.hw));
        match t {
            Target::Gap { erase: Some(p), .. } => self.t.tf(plan::summary_target_key(t), &[p.path.clone(), size]),
            Target::Shrink { partition, .. } => self.t.tf(plan::summary_target_key(t), &[partition.path.clone(), size]),
            _ => self.t.tf(plan::summary_target_key(t), &[t.disk().to_string(), size]),
        }
    }

    fn draw_plan(&self, f: &mut Frame, area: Rect) {
        let [top, rest] = Layout::vertical([Constraint::Length(3), Constraint::Min(3)]).areas(area);
        let lines = vec![
            Line::from(Span::styled(
                self.t.t("plan.done"),
                Style::new().fg(ACCENT).add_modifier(Modifier::BOLD),
            )),
            Line::from(self.t.tf("plan.saved", std::slice::from_ref(&self.plan_path))),
            Line::from(Span::styled(self.t.t("plan.not_run"), Style::new().fg(AMBER))),
        ];
        f.render_widget(Paragraph::new(lines), top);
        let total = self.plan_text.lines().count() as u16;
        let max_scroll = total.saturating_sub(rest.height.saturating_sub(2));
        let text: Vec<Line> = self
            .plan_text
            .lines()
            .map(|l| {
                let style = if l.starts_with("# =====") {
                    Style::new().fg(ACCENT).add_modifier(Modifier::BOLD)
                } else if l.trim_start().starts_with('#') {
                    Style::new().fg(Color::DarkGray)
                } else {
                    Style::new()
                };
                Line::from(Span::styled(l.to_string(), style))
            })
            .collect();
        f.render_widget(
            Paragraph::new(text)
                .scroll((self.plan_scroll.min(max_scroll), 0))
                .block(Block::bordered().border_style(Style::new().fg(Color::DarkGray))),
            rest,
        );
    }

    fn draw_picker(&self, f: &mut Frame, area: Rect, p: &Picker) {
        let w = area.width.min(96);
        let h = area.height.saturating_sub(4).max(8);
        let rect = Rect {
            x: area.x + (area.width - w) / 2,
            y: area.y + 2,
            width: w,
            height: h.min(area.height),
        };
        f.render_widget(Clear, rect);
        let block = Block::bordered()
            .title(format!(" {} ", p.title))
            .border_style(Style::new().fg(ACCENT));
        let inner = block.inner(rect);
        f.render_widget(block, rect);
        let [filter, list] = Layout::vertical([Constraint::Length(2), Constraint::Min(1)]).areas(inner);
        f.render_widget(
            Paragraph::new(vec![
                Line::from(vec![
                    Span::styled(format!("{}: ", self.t.t("ui.search")), Style::new().fg(Color::Gray)),
                    Span::raw(format!("{}_", p.filter)),
                ]),
                Line::from(Span::styled(
                    self.t.t("ui.help.picker"),
                    Style::new().fg(Color::Gray),
                )),
            ]),
            filter,
        );
        let vis = p.visible();
        let pos = vis.iter().position(|&i| i == p.cursor).unwrap_or(0);
        let rows = list.height as usize;
        let start = pos
            .saturating_sub(rows.saturating_sub(1))
            .min(pos.saturating_sub(rows / 2));
        let lines: Vec<Line> = vis
            .iter()
            .skip(start)
            .take(rows)
            .map(|&i| {
                let item = &p.items[i];
                let selected = i == p.cursor;
                let mut style = if item.enabled {
                    Style::new()
                } else {
                    Style::new().fg(Color::DarkGray)
                };
                if selected {
                    style = style.add_modifier(Modifier::REVERSED);
                }
                Line::from(Span::styled(
                    format!("{}{}", if selected { "▸ " } else { "  " }, item.label),
                    style,
                ))
            })
            .collect();
        f.render_widget(Paragraph::new(lines), list);
    }
}

fn mode_key(m: DiskMode) -> &'static str {
    match m {
        DiskMode::WholeDisk => "whole",
        DiskMode::FreeSpace => "free",
        DiskMode::Shrink => "shrink",
        DiskMode::Reinstall => "reinstall",
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use ratatui::backend::TestBackend;
    use ratatui::Terminal;

    fn app() -> App {
        let dir = std::path::PathBuf::from(env!("CARGO_MANIFEST_DIR"));
        let hw = Hardware::load(&dir.join("tests/cases/pc-no-windows-en/hardware.toml")).unwrap();
        let pk = crate::packages::load(&dir.join("../packages")).unwrap();
        let out = std::env::temp_dir().join(format!("wabi-tui-test-{}.sh", std::process::id()));
        App::new(hw, pk, Answers::default(), out, false)
    }

    #[test]
    fn fallback_copy_is_private_and_never_reuses_a_name() {
        use std::os::unix::fs::PermissionsExt;
        let a = save_private_copy("one").unwrap();
        let b = save_private_copy("two").unwrap();
        assert_ne!(a, b);
        assert_eq!(std::fs::metadata(&a).unwrap().permissions().mode() & 0o777, 0o600);
        assert!(!a.ends_with("wabi-install-plan.sh"), "the name must not be predictable");
        let _ = (std::fs::remove_file(a), std::fs::remove_file(b));
    }

    fn press(a: &mut App, code: KeyCode) {
        a.on_key(code, KeyModifiers::NONE);
    }

    fn typed(a: &mut App, s: &str) {
        for c in s.chars() {
            press(a, KeyCode::Char(c));
        }
    }

    fn render(a: &App) -> String {
        let mut term = Terminal::new(TestBackend::new(110, 40)).unwrap();
        term.draw(|f| a.draw(f)).unwrap();
        term.backend()
            .buffer()
            .content()
            .iter()
            .map(|c| c.symbol())
            .collect::<Vec<_>>()
            .join("")
    }

    /// Walks the whole interface with key presses, in English, ending with the plan.
    #[test]
    fn full_walkthrough_with_keys() {
        let mut a = app();
        assert!(render(&a).contains("Idioma y teclado"), "starts in Spanish (base)");
        // step 1: language (the texts change right away) and keyboard
        press(&mut a, KeyCode::Enter);
        typed(&mut a, "en_US");
        press(&mut a, KeyCode::Enter);
        assert_eq!(a.a.language, "en_US.UTF-8");
        assert_eq!(
            a.a.keyboard, "us",
            "keyboard follows the language until the user chooses one"
        );
        assert!(
            render(&a).contains("Language and keyboard"),
            "texts switched to English at once"
        );
        for _ in 0..3 {
            press(&mut a, KeyCode::Down);
        }
        press(&mut a, KeyCode::Enter);
        // step 2: no Wi-Fi on this PC
        assert_eq!(a.step, 1);
        press(&mut a, KeyCode::Enter);
        // step 3: this disk already has something, so erasing it all is not what comes chosen; whole disk + the disk
        assert_eq!(a.step, 2);
        assert_eq!(a.a.disk.mode, DiskMode::FreeSpace);
        press(&mut a, KeyCode::Enter);
        press(&mut a, KeyCode::Up);
        press(&mut a, KeyCode::Enter);
        assert_eq!(a.a.disk.mode, DiskMode::WholeDisk);
        assert_eq!(a.a.disk.disk, "/dev/sda", "the only disk comes chosen");
        press(&mut a, KeyCode::Down);
        press(&mut a, KeyCode::Enter); // disk picker
        press(&mut a, KeyCode::Enter);
        assert_eq!(a.a.disk.disk, "/dev/sda");
        assert!(render(&a).contains("erases data"));
        press(&mut a, KeyCode::Down);
        press(&mut a, KeyCode::Enter);
        // step 4: user
        assert_eq!(a.step, 3);
        typed(&mut a, "alex");
        press(&mut a, KeyCode::Down);
        typed(&mut a, "test-password-123");
        press(&mut a, KeyCode::Down);
        typed(&mut a, "test-password-124");
        for _ in 0..3 {
            press(&mut a, KeyCode::Down);
        }
        assert!(
            render(&a).contains("forever"),
            "LUKS warning is visible and on by default"
        );
        press(&mut a, KeyCode::Down);
        press(&mut a, KeyCode::Enter);
        assert_eq!(a.step, 3, "different passwords block the step");
        for _ in 0..3 {
            press(&mut a, KeyCode::Up);
        }
        press(&mut a, KeyCode::Backspace);
        typed(&mut a, "3");
        for _ in 0..2 {
            press(&mut a, KeyCode::Down);
        }
        press(&mut a, KeyCode::Char(' ')); // turn LUKS off
        assert!(!a.a.user.encrypt);
        press(&mut a, KeyCode::Down);
        press(&mut a, KeyCode::Enter);
        // step 5: time zone and name
        assert_eq!(a.step, 4);
        a.tz_rx = None;
        press(&mut a, KeyCode::Enter);
        typed(&mut a, "New_York");
        press(&mut a, KeyCode::Enter);
        press(&mut a, KeyCode::Down);
        press(&mut a, KeyCode::Down);
        press(&mut a, KeyCode::Enter);
        // step 6: browsers (Brave ticked by default), add Firefox, review
        assert_eq!(a.step, 5);
        assert!(a.a.browser("brave"));
        press(&mut a, KeyCode::Down);
        press(&mut a, KeyCode::Char(' '));
        assert!(a.a.browser("firefox"));
        for _ in 0..3 {
            press(&mut a, KeyCode::Down);
        }
        press(&mut a, KeyCode::Enter);
        assert!(a.screen == Screen::Summary);
        let summary = render(&a);
        assert!(summary.contains("ERASED") && summary.contains("sda"));
        press(&mut a, KeyCode::Enter); // without typing the disk name: refused
        assert!(a.screen == Screen::Summary);
        typed(&mut a, "sda");
        press(&mut a, KeyCode::Enter);
        assert!(a.screen == Screen::Plan, "{:?}", a.message);
        assert!(a.plan_text.contains("sgdisk --zap-all") && a.plan_text.contains("installation plan"));
        assert!(!a.plan_text.contains("test-password"));
        assert!(render(&a).contains("No command was run"));
        let _ = std::fs::remove_file(&a.out);
    }

    #[test]
    fn esc_goes_back_and_every_step_draws() {
        let mut a = app();
        for step in 0..STEPS {
            a.enter_step(step);
            a.tz_rx = None;
            assert!(!render(&a).trim().is_empty());
        }
        a.enter_step(3);
        press(&mut a, KeyCode::Esc);
        assert_eq!(a.step, 2);
        for m in [DiskMode::WholeDisk, DiskMode::FreeSpace, DiskMode::Shrink] {
            a.a.disk.mode = m;
            a.a.disk.disk = "/dev/sda".into();
            a.enter_step(2);
            assert!(!render(&a).is_empty());
            a.open_picker(Id::DiskPartition);
            a.picker = None;
        }
    }

    /// `cargo test dump_screens -- --ignored --nocapture` prints how the screens look (as text).
    #[test]
    #[ignore]
    fn dump_screens() {
        let dir = std::path::PathBuf::from(env!("CARGO_MANIFEST_DIR"));
        let hw = Hardware::load(&dir.join("tests/cases/laptop-windows-luks/hardware.toml")).unwrap();
        let pk = crate::packages::load(&dir.join("../packages")).unwrap();
        let mut a = App::new(
            hw,
            pk,
            Answers::load(&dir.join("tests/cases/laptop-windows-luks/answers.toml")).unwrap(),
            "/tmp/x.sh".into(),
            false,
        );
        a.password2 = a.a.user.password.clone();
        let show = |a: &App| {
            let mut term = Terminal::new(TestBackend::new(110, 34)).unwrap();
            term.draw(|f| a.draw(f)).unwrap();
            let buf = term.backend().buffer().clone();
            for y in 0..buf.area.height {
                let line: String = (0..buf.area.width).map(|x| buf[(x, y)].symbol().to_string()).collect();
                println!("{}", line.trim_end());
            }
            println!("{}", "=".repeat(110));
        };
        for step in [0, 2, 3, 5] {
            a.enter_step(step);
            a.tz_rx = None;
            show(&a);
        }
        a.screen = Screen::Summary;
        show(&a);
        a.screen = Screen::Steps;
        a.enter_step(2);
        a.open_picker(Id::DiskMode);
        show(&a);
    }
}
