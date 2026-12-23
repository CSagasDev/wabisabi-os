// Plan tests: the three cases in tests/cases/ must build, pass `bash -n` (syntax only: the plan is
// never executed), keep the password out and contain what each case promises.

use wabi_installer::answers::{Answers, DiskMode};
use wabi_installer::i18n::I18n;
use wabi_installer::{packages, plan, system};
use std::path::PathBuf;
use std::process::Command;

fn root() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
}

fn case(name: &str) -> (Answers, system::Hardware) {
    let dir = root().join("tests/cases").join(name);
    (
        Answers::load(&dir.join("answers.toml")).unwrap(),
        system::Hardware::load(&dir.join("hardware.toml")).unwrap(),
    )
}

fn build(a: &Answers, hw: &system::Hardware, lang: &str) -> Result<String, Vec<String>> {
    let pk = packages::load(&root().join("../packages")).expect("packages/ next to the installer");
    plan::build(a, hw, &pk, &I18n::new(lang)).map(|p| p.render())
}

fn bash_syntax_ok(text: &str) -> bool {
    use std::io::Write;
    let mut child = Command::new("bash")
        .arg("-n")
        .stdin(std::process::Stdio::piped())
        .spawn()
        .unwrap();
    child.stdin.take().unwrap().write_all(text.as_bytes()).unwrap();
    child.wait().unwrap().success()
}

#[test]
fn laptop_with_windows_and_luks() {
    let (a, hw) = case("laptop-windows-luks");
    let p = build(&a, &hw, &a.ui_language()).unwrap();
    assert!(bash_syntax_ok(&p));
    assert!(!p.contains(&a.user.password), "the password must never be in the plan");
    for needle in [
        "ntfsresize --no-action", "luksFormat", "cryptdevice=UUID=", "resume_offset=", "@swap", "HOOKS=(base udev autodetect microcode modconf kms keyboard keymap consolefont block encrypt resume filesystems)",
        "reged -x", "mount -t ntfs3 -o ro", "limine-snapper-sync", "wabi.conf", "QT_QPA_PLATFORMTHEME=qt6ct", "lock=password", "brave-bin", " firefox", " linux-cachyos", " wabisabi-shell", "wabi-autologin on", "[cachyos]", "pacman-key --lsign-key F3B607488DB35A47", "[wabi]\\nServer = https://github.com/CSagasDev/wabisabi-packages/", "touch -d 2020-01-01 /mnt/var/lib/pacman/sync/wabi.db",
        "snapper --no-dbus -c root create-config", " mkinitcpio ", " cryptsetup", "passwd --lock root", "sgdisk -d 3", "-u 3:bbbbbbbb",
    ] {
        assert!(p.contains(needle), "missing in the plan: {needle}");
    }
    assert!(!p.contains("google-chrome"), "Chrome was not chosen");
    assert!(
        !p.contains("hwclock --systohc"),
        "with Windows the hardware clock is not written"
    );
    assert!(!p.contains("lock=no-password"), "no-password was not chosen");
    assert!(p.contains("week_start=sunday\nclock=24h\n"), "factory values for every country");
    // Windows' own EFI partition and the recovery partition are never touched
    for line in p.lines().filter(|l| l.contains("nvme0n1p1'")) {
        assert_eq!(line, "boot_entry Windows '/dev/nvme0n1p1' EFI/Microsoft/Boot/bootmgfw.efi");
    }
    assert!(!p.contains("sgdisk -d 1") && !p.contains("sgdisk -d 4"));
}

#[test]
fn pc_without_windows_in_english() {
    let (a, hw) = case("pc-no-windows-en");
    let p = build(&a, &hw, &a.ui_language()).unwrap();
    assert!(bash_syntax_ok(&p));
    for needle in [
        "sgdisk --zap-all",
        "nvidia-open-dkms",
        "intel-ucode",
        "hwclock --systohc",
        "lock=no-password",
        "week_start=sunday\nclock=24h\n",
        "wabi-autologin on",
        "google-chrome",
        "language=en",
        "Plan",
    ] {
        // "Plan" only to make sure the English text is in use (header says "installation plan")
        let needle = if needle == "Plan" { "installation plan" } else { needle };
        assert!(p.contains(needle), "missing in the plan: {needle}");
    }
    // the PAM service comes in the package wabisabi-shell, the plan never writes it
    assert!(!p.contains("/etc/pam.d/wabi-no-password"));
    assert!(p.contains(" wabisabi-shell"), "wabisabi-shell is always installed");
    // what was left behind: the old login, Arch's kernel, packages that do not exist
    for old in [" yazi", " zoxide", "/usr/bin/fish", "sddm", " linux ", "wabi-base", "wabi-first-boot", ".invalid"] {
        assert!(!p.contains(old), "not any more: {old}");
    }
    assert!(!p.contains("clock=12h"));
    assert!(!p.contains("cryptsetup") && !p.contains("hibernate=true") && !p.contains("@swap"));
    assert!(!p.contains("reged"), "no Windows, no registry reading");
    assert!(!p.contains("Fuera de esta"), "English text expected");
}

#[test]
fn reinstall_keeps_home() {
    let (a, hw) = case("reinstall-keep-home");
    let p = build(&a, &hw, "es").unwrap();
    assert!(bash_syntax_ok(&p));
    assert!(p.contains("btrfs subvolume delete --recursive /run/wabi/btrfs/@\n"));
    assert!(!p.contains("sgdisk") && !p.contains("mkfs.btrfs") && !p.contains("luksFormat"));
    assert!(!p.contains("@home\n") || !p.contains("subvolume delete --recursive /run/wabi/btrfs/@home"));
    assert!(p.contains("cryptsetup open \"$ROOT\" cryptroot </dev/tty\n"));
}

#[test]
fn destructive_needs_confirmation() {
    let (mut a, hw) = case("pc-no-windows-en");
    a.confirm = false;
    let err = build(&a, &hw, "en").unwrap_err();
    assert!(err.iter().any(|e| e.contains("confirm")));
}

#[test]
fn rejects_bad_answers() {
    let (mut a, hw) = case("pc-no-windows-en");
    a.user.name = "Root".into();
    a.user.password = String::new();
    a.system.hostname = "mi pc".into();
    a.disk.disk = "/dev/nope".into();
    let err = build(&a, &hw, "en").unwrap_err();
    assert!(err.len() >= 4, "{err:?}");
}

#[test]
fn any_password_is_fine() {
    let (mut a, hw) = case("laptop-windows-luks");
    a.user.password = "1".into();
    assert!(build(&a, &hw, "es").is_ok(), "how long it is, each one decides");
}

#[test]
fn windows_and_efi_partitions_cannot_be_erased() {
    let (mut a, hw) = case("laptop-windows-luks");
    a.disk.mode = DiskMode::FreeSpace;
    for part in ["/dev/nvme0n1p1", "/dev/nvme0n1p2", "/dev/nvme0n1p3", "/dev/nvme0n1p4"] {
        a.disk.partition = part.into();
        assert!(build(&a, &hw, "es").is_err(), "{part} must not be erasable");
    }
}

#[test]
fn the_live_usb_is_never_a_target() {
    let (mut a, hw) = case("laptop-windows-luks");
    a.disk.mode = DiskMode::WholeDisk;
    a.disk.disk = "/dev/sdb".into();
    a.confirm = true;
    assert!(build(&a, &hw, "es").is_err());
}

#[test]
fn shrink_leaves_room_for_the_other_system() {
    let (mut a, hw) = case("laptop-windows-luks");
    a.disk.size_gib = 395; // would leave 5 GiB to Windows
    assert!(build(&a, &hw, "es").is_err());
}

#[test]
fn no_windows_no_clock_fix_when_already_utc() {
    let (a, mut hw) = case("laptop-windows-luks");
    hw.windows.utc_clock = Some(true);
    let p = build(&a, &hw, "es").unwrap();
    assert!(bash_syntax_ok(&p));
    assert!(!p.contains("reged"));
}
