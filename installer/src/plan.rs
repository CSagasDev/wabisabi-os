// Wabi installer · THE PLAN: the exact commands, in order, as a bash script. In simulation it is only shown and saved
// to a file; with --real (only from a live USB) main.rs runs it.
//
// Rules for what is written here:
//  - the password never appears: the plan refers to $WABI_PASSWORD;
//  - every value that comes from the user is validated before (answers::validate) and quoted with sq();
//  - section titles and notes come from the language files; commands and file contents are code.

use crate::answers::{self, Answers, DiskMode};
use crate::disk::{self, Target, EFI_GIB, EFI_LABEL, ROOT_LABEL};
use crate::i18n::I18n;
use crate::packages::{self, Packages};
use crate::system::Hardware;

/// The version of WabiSabi OS (the file VERSION; packaging/version changes it).
pub fn version() -> &'static str {
    include_str!("../../VERSION").trim()
}
/// "0.1.0 · Ensō": with the name of versions.tsv.
pub fn version_name() -> String {
    let v = version();
    let short = v.rsplit_once('.').map_or(v, |(a, _)| a);
    let name = include_str!("../../versions.tsv")
        .lines()
        .find_map(|l| l.strip_prefix(short).and_then(|r| r.strip_prefix('\t')))
        .and_then(|r| r.split('\t').next());
    name.map_or(v.to_string(), |n| format!("{v} · {n}"))
}
/// The name of the distro: the boot menu, /etc/os-release and the first snapshot.
pub const OS_NAME: &str = "WabiSabi OS";
/// CachyOS' signing key (the one of their own cachyos-repo.sh).
pub const CACHYOS_KEY: &str = "F3B607488DB35A47";
/// Where Wabi's updates come from: the files of a GitHub release (packaging/publish puts them there).
const WABI_STORE: &str = "https://github.com/CSagasDev/wabisabi-packages/releases/download/x86_64";

pub struct PlanStep {
    pub title: String,
    pub lines: Vec<String>,
}

pub struct Plan {
    pub header: Vec<String>,
    pub steps: Vec<PlanStep>,
}

impl Plan {
    pub fn render(&self) -> String {
        let mut out = String::from("#!/usr/bin/env bash\n");
        for l in &self.header {
            out.push_str(&format!("# {l}\n"));
        }
        out.push_str("set -Eeuo pipefail\n");
        out.push_str("trap 'echo \"!! line $LINENO: $BASH_COMMAND\" >&2' ERR\n");
        for (i, s) in self.steps.iter().enumerate() {
            out.push_str(&format!("\n# ===== {}. {} =====\n", i + 1, s.title));
            let progress = format!("[{}/{}] {}", i + 1, self.steps.len(), s.title);
            out.push_str(&format!("echo; echo {}\n", sq(&progress)));
            for l in &s.lines {
                out.push_str(l);
                out.push('\n');
            }
        }
        out
    }

    /// Number of real commands (not comments or blanks), for the summary.
    pub fn command_count(&self) -> usize {
        self.steps
            .iter()
            .flat_map(|s| &s.lines)
            .filter(|l| !l.starts_with('#') && !l.trim().is_empty())
            .count()
    }
}

/// Single-quotes a value for the shell.
pub fn sq(s: &str) -> String {
    format!("'{}'", s.replace('\'', r"'\''"))
}

struct Builder<'a> {
    t: &'a I18n,
    steps: Vec<PlanStep>,
}

impl<'a> Builder<'a> {
    fn step(&mut self, key: &str) {
        self.steps.push(PlanStep {
            title: self.t.t(key),
            lines: Vec::new(),
        });
    }
    fn cmd(&mut self, c: impl Into<String>) {
        self.steps.last_mut().expect("step first").lines.push(c.into());
    }
    fn raw_comment(&mut self, c: &str) {
        self.cmd(format!("# {c}"));
    }
    fn note(&mut self, key: &str, args: &[&str]) {
        let text = self.t.tf(key, args);
        for line in text.lines() {
            self.cmd(format!("# {line}"));
        }
    }
    /// writes a file in the target system (creates its folder); content goes in a quoted heredoc
    fn file(&mut self, path: &str, mode: &str, content: &str) {
        self.cmd(format!(
            "install -Dm{mode} /dev/stdin /mnt{path} <<'WABI_EOF'\n{}\nWABI_EOF",
            content.trim_end_matches('\n')
        ));
    }
    fn chroot(&mut self, c: &str) {
        self.cmd(format!("arch-chroot /mnt {c}"));
    }
}

pub fn build(a: &Answers, hw: &Hardware, pk: &Packages, t: &I18n) -> Result<Plan, Vec<String>> {
    let problems = answers::validate(a, hw);
    if !problems.is_empty() {
        return Err(problems.iter().map(|p| t.tf(p.key, &p.args)).collect());
    }
    let target = answers::resolve_target(a, hw).map_err(|p| vec![t.tf(p.key, &p.args)])?;
    if target.destructive() && !a.confirm {
        return Err(vec![t.t("val.confirm")]);
    }

    let mut b = Builder { t, steps: Vec::new() };
    let user = &a.user.name;
    let disk_info = hw.disks.iter().find(|d| d.path == target.disk()).expect("validated");
    let encrypted = match &target {
        Target::Reinstall { encrypted, .. } => *encrypted,
        _ => a.user.encrypt,
    };
    let hibernate = a.software.hibernate && hw.laptop;
    let windows = disk::find_windows(hw);
    let (xkb_default_layout, xkb_default_variant) = crate::locale::xkb_for(&a.keyboard);
    let xkb_layout = if a.xkb_layout.is_empty() {
        xkb_default_layout
    } else {
        a.xkb_layout.clone()
    };
    let xkb_variant = if a.xkb_layout.is_empty() {
        xkb_default_variant
    } else {
        a.xkb_variant.clone()
    };

    // ---------- 1 · checks and variables ----------
    b.step("plan.s.checks");
    b.cmd("[ -d /sys/firmware/efi ] || { echo 'not booted in UEFI mode' >&2; exit 1; }");
    b.cmd("[ -d /run/archiso ] || { echo 'must run from a live USB (Wabi or Arch)' >&2; exit 1; }");
    b.cmd("WABI_REPO=${WABI_REPO:-/run/wabi/repo}");
    b.cmd("ls \"$WABI_REPO\"/wabisabi-shell-*.pkg.tar.zst >/dev/null || { echo \"no Wabi package in $WABI_REPO\" >&2; exit 1; }");
    b.cmd(": \"${WABI_PASSWORD:?the installer passes the password here, never on the command line}\"");
    b.cmd(format!("DISK={}", sq(target.disk())));

    // ---------- 2 · disk ----------
    b.step("plan.s.disk");
    let (efi_path, root_path) = match &target {
        Target::Reinstall { efi, root, .. } => {
            b.note("plan.note.reinstall", &[]);
            (efi.path.clone(), root.path.clone())
        }
        Target::WholeDisk { .. } => {
            let nums = [1u32, 2];
            let (efi, root) = (
                disk::partition_name(&disk_info.path, nums[0]),
                disk::partition_name(&disk_info.path, nums[1]),
            );
            b.note("plan.note.whole_disk", &[&disk_info.path]);
            b.cmd("sgdisk --zap-all \"$DISK\"");
            b.cmd("wipefs --all --force \"$DISK\"");
            b.cmd(format!(
                "sgdisk -n 1:0:+{EFI_GIB}G -t 1:ef00 -c 1:{EFI_LABEL} \"$DISK\""
            ));
            b.cmd(format!("sgdisk -n 2:0:0 -t 2:8304 -c 2:{ROOT_LABEL} \"$DISK\""));
            (efi, root)
        }
        Target::Gap { gap, erase, .. } => {
            let freed = erase.as_ref().map(|p| p.number);
            let nums = disk::free_numbers(disk_info, 2, freed);
            if let Some(p) = erase {
                b.note("plan.note.erase_partition", &[&p.path]);
                b.cmd(format!("wipefs --all {}", sq(&p.path)));
                b.cmd(format!("sgdisk -d {} \"$DISK\"", p.number));
            }
            let efi_end = gap.start + EFI_GIB * disk::GIB - 1;
            b.cmd(format!(
                "sgdisk -n {}:{}:{} -t {}:ef00 -c {}:{EFI_LABEL} \"$DISK\"",
                nums[0], gap.start, efi_end, nums[0], nums[0]
            ));
            b.cmd(format!(
                "sgdisk -n {}:{}:{} -t {}:8304 -c {}:{ROOT_LABEL} \"$DISK\"",
                nums[1],
                efi_end + 1,
                gap.end - 1,
                nums[1],
                nums[1]
            ));
            (
                disk::partition_name(&disk_info.path, nums[0]),
                disk::partition_name(&disk_info.path, nums[1]),
            )
        }
        Target::Shrink {
            partition: p,
            new_size,
            gap,
            ..
        } => {
            let nums = disk::free_numbers(disk_info, 2, None);
            let fs_bytes = new_size * 512 - 1024 * 1024;
            b.note("plan.note.shrink", &[&p.path, &disk::size_text(*new_size)]);
            match p.fstype.as_str() {
                "ntfs" => {
                    b.cmd(format!("ntfsresize --no-action --size {fs_bytes} {}", sq(&p.path)));
                    b.cmd(format!("printf 'y\\n' | ntfsresize --size {fs_bytes} {}", sq(&p.path)));
                }
                _ => {
                    b.cmd(format!("e2fsck -f -y {}", sq(&p.path)));
                    b.cmd(format!("resize2fs {} {}K", sq(&p.path), fs_bytes / 1024));
                }
            }
            // same start, type, name and unique id: Windows still finds its partition
            b.cmd(format!("sgdisk -d {} \"$DISK\"", p.number));
            let mut recreate = format!(
                "sgdisk -n {}:{}:{} -t {}:{}",
                p.number,
                p.start,
                p.start + new_size - 1,
                p.number,
                p.gpt_type
            );
            if !p.gpt_label.is_empty() {
                recreate.push_str(&format!(" -c {}:{}", p.number, sq(&p.gpt_label)));
            }
            if !p.partuuid.is_empty() {
                recreate.push_str(&format!(" -u {}:{}", p.number, p.partuuid));
            }
            b.cmd(format!("{recreate} \"$DISK\""));
            let efi_end = gap.start + EFI_GIB * disk::GIB - 1;
            b.cmd(format!(
                "sgdisk -n {}:{}:{} -t {}:ef00 -c {}:{EFI_LABEL} \"$DISK\"",
                nums[0], gap.start, efi_end, nums[0], nums[0]
            ));
            b.cmd(format!(
                "sgdisk -n {}:{}:{} -t {}:8304 -c {}:{ROOT_LABEL} \"$DISK\"",
                nums[1],
                efi_end + 1,
                gap.end - 1,
                nums[1],
                nums[1]
            ));
            (
                disk::partition_name(&disk_info.path, nums[0]),
                disk::partition_name(&disk_info.path, nums[1]),
            )
        }
    };
    if !matches!(target, Target::Reinstall { .. }) {
        b.cmd("partprobe \"$DISK\" && udevadm settle");
    }
    b.cmd(format!("EFI={}", sq(&efi_path)));
    b.cmd(format!("ROOT={}", sq(&root_path)));

    // ---------- 3 · encryption ----------
    b.step("plan.s.encryption");
    if encrypted {
        if matches!(target, Target::Reinstall { .. }) {
            b.note("plan.note.luks_reinstall", &[]);
            b.cmd("cryptsetup open \"$ROOT\" cryptroot </dev/tty");
        } else {
            b.note("plan.note.luks", &[]);
            b.cmd("printf '%s' \"$WABI_PASSWORD\" | cryptsetup luksFormat --type luks2 --batch-mode --key-file=- \"$ROOT\"");
            b.cmd("printf '%s' \"$WABI_PASSWORD\" | cryptsetup open --key-file=- \"$ROOT\" cryptroot");
        }
        b.cmd("BTRFS_DEV=/dev/mapper/cryptroot");
        b.cmd("LUKS_UUID=$(cryptsetup luksUUID \"$ROOT\")");
    } else {
        b.raw_comment(&t.t("plan.note.no_luks"));
        b.cmd("BTRFS_DEV=\"$ROOT\"");
    }

    // ---------- 4 · btrfs ----------
    b.step("plan.s.filesystem");
    let mnt_opts = "noatime,compress=zstd:3";
    if let Target::Reinstall { .. } = target {
        b.cmd("mkfs.fat -F32 -n WABI \"$EFI\"");
        b.cmd("mkdir -p /run/wabi/btrfs && mount -o subvolid=5 \"$BTRFS_DEV\" /run/wabi/btrfs");
        b.note("plan.note.keep_home", &[]);
        b.cmd("btrfs subvolume delete --recursive /run/wabi/btrfs/@");
        b.cmd("btrfs subvolume create /run/wabi/btrfs/@");
        if hibernate {
            b.cmd("btrfs subvolume show /run/wabi/btrfs/@swap >/dev/null 2>&1 || btrfs subvolume create /run/wabi/btrfs/@swap");
        }
        b.cmd("umount /run/wabi/btrfs");
    } else {
        b.cmd("mkfs.fat -F32 -n WABI \"$EFI\"");
        b.cmd(format!("mkfs.btrfs -f -L {ROOT_LABEL} \"$BTRFS_DEV\""));
        b.cmd("mount \"$BTRFS_DEV\" /mnt");
        b.cmd("btrfs subvolume create /mnt/@");
        b.cmd("btrfs subvolume create /mnt/@home");
        if hibernate {
            b.cmd("btrfs subvolume create /mnt/@swap");
        }
        b.cmd("umount /mnt");
    }

    // ---------- 5 · mounts ----------
    b.step("plan.s.mounts");
    b.cmd(format!("mount -o {mnt_opts},subvol=@ \"$BTRFS_DEV\" /mnt"));
    b.cmd("mkdir -p /mnt/home /mnt/boot");
    b.cmd(format!("mount -o {mnt_opts},subvol=@home \"$BTRFS_DEV\" /mnt/home"));
    b.cmd("mount -o umask=0077 \"$EFI\" /mnt/boot");
    if hibernate {
        b.note("plan.note.swapfile", &[&hw.ram_mib.to_string()]);
        b.cmd("mkdir -p /mnt/swap");
        b.cmd("mount -o noatime,subvol=@swap \"$BTRFS_DEV\" /mnt/swap");
        b.cmd("rm -f /mnt/swap/swapfile");
        b.cmd(format!(
            "btrfs filesystem mkswapfile --size {}M --uuid clear /mnt/swap/swapfile",
            hw.ram_mib
        ));
        b.cmd("RESUME_OFFSET=$(btrfs inspect-internal map-swapfile -r /mnt/swap/swapfile)");
    }

    // ---------- 6 · settings the installer packages read while installing ----------
    b.step("plan.s.pre_config");
    b.note("plan.note.pre_config", &[]);
    if !encrypted {
        b.cmd("ROOT_UUID=$(blkid -s UUID -o value \"$ROOT\")");
    }
    let mut cmdline = if encrypted {
        String::from("cryptdevice=UUID=${LUKS_UUID}:cryptroot root=/dev/mapper/cryptroot")
    } else {
        String::from("root=UUID=${ROOT_UUID}")
    };
    cmdline.push_str(" rootflags=subvol=@ rw rootfstype=btrfs zswap.enabled=0 quiet");
    if hibernate {
        let dev = if encrypted {
            "/dev/mapper/cryptroot"
        } else {
            "UUID=${ROOT_UUID}"
        };
        cmdline.push_str(&format!(" resume={dev} resume_offset=${{RESUME_OFFSET}}"));
    }
    // expanded now, so the real UUIDs are written (unquoted heredoc on purpose)
    b.cmd("mkdir -p /mnt/etc/default /mnt/etc/mkinitcpio.conf.d");
    b.cmd(format!(
        "cat > /mnt/etc/default/limine <<WABI_EOF\nTARGET_OS_NAME=\"{OS_NAME}\"\nESP_PATH=\"/boot\"\nKERNEL_CMDLINE[default]+=\"{cmdline}\"\nBOOT_ORDER=\"*, *fallback, Snapshots\"\nWABI_EOF"
    ));
    let mut hooks = vec![
        "base",
        "udev",
        "autodetect",
        "microcode",
        "modconf",
        "kms",
        "keyboard",
        "keymap",
        "consolefont",
        "block",
    ];
    if encrypted {
        hooks.push("encrypt");
    }
    if hibernate {
        hooks.push("resume");
    }
    hooks.push("filesystems");
    b.file(
        "/etc/mkinitcpio.conf.d/wabi.conf",
        "644",
        &format!("HOOKS=({})", hooks.join(" ")),
    );
    let mut vconsole = format!("KEYMAP={}\nXKBLAYOUT={}", a.keyboard, xkb_layout);
    if !xkb_variant.is_empty() {
        vconsole.push_str(&format!("\nXKBVARIANT={xkb_variant}"));
    }
    b.file("/etc/vconsole.conf", "644", &vconsole);
    // the menu's settings only: the kernel's entry is added while the packages install, and the other systems go after it.
    // default_entry 2 = the kernel (1 is "Wabi", the group it is in)
    b.cmd("printf 'timeout: 0\\ndefault_entry: 2\\ninterface_branding: WabiSabi OS\\n' > /mnt/boot/limine.conf");
    b.file(
        "/etc/limine-snapper-sync.conf",
        "644",
        "LIMIT_USAGE_PERCENT=85\nEXCLUDE_SNAPSHOT_ENTRIES=\"Windows*, windows*\"\nRESTORE_METHOD=replace\nSNAPSHOT_FORMAT_CHOICE=2",
    );

    // ---------- 7 · repositories ----------
    b.step("plan.s.repos");
    // the fastest servers from here (the new system keeps the list); if it cannot tell, the ones of the USB
    b.cmd(format!("echo {}", sq(&t.t("plan.say.mirrors"))));
    b.cmd("if command -v reflector >/dev/null && timeout 90 reflector --protocol https --age 12 --latest 20 --fastest 6 --threads 6 --download-timeout 5 --save /run/wabi/mirrorlist >/dev/null 2>&1 && grep -q '^Server' /run/wabi/mirrorlist; then cp /run/wabi/mirrorlist /etc/pacman.d/mirrorlist; fi");
    b.note("plan.note.repos", &[]);
    b.cmd(format!("pacman-key --recv-keys {CACHYOS_KEY} --keyserver keyserver.ubuntu.com"));
    b.cmd(format!("pacman-key --lsign-key {CACHYOS_KEY}"));
    // the best of the levels this processor has: x86_64_v4, x86_64_v3 or nothing (the general repo is always there)
    b.cmd("CPU_LEVEL=$(/lib/ld-linux-x86-64.so.2 --help | sed -n 's/^ *x86-64-\\(v[34]\\) (supported.*/\\1/p' | head -n1)");
    b.cmd("mkdir -p /run/wabi");
    b.cmd("repo-add -q \"$WABI_REPO/wabi.db.tar.gz\" \"$WABI_REPO\"/*.pkg.tar.zst");
    b.cmd("sed '/^Architecture/d' /etc/pacman.conf | sed \"/^\\[options\\]/a Architecture = x86_64${CPU_LEVEL:+ x86_64_$CPU_LEVEL}\" > /run/wabi/pacman.conf");
    b.cmd("{");
    b.cmd("  [ -z \"$CPU_LEVEL\" ] || printf '\\n[cachyos-%s]\\nServer = https://mirror.cachyos.org/repo/x86_64_%s/$repo\\n' \"$CPU_LEVEL\" \"$CPU_LEVEL\"");
    b.cmd("  printf '\\n[cachyos]\\nServer = https://mirror.cachyos.org/repo/x86_64/$repo\\n'");
    b.cmd("  printf '\\n[wabi]\\nSigLevel = Optional TrustAll\\nServer = file://%s\\n' \"$WABI_REPO\"");
    b.cmd("} >> /run/wabi/pacman.conf");

    // ---------- 8 · packages ----------
    b.step("plan.s.pacstrap");
    let mut list = packages::pacstrap_list(pk, hw);
    list.extend(a.software.browsers.iter().filter_map(|x| packages::repo_for(x)).map(String::from));
    // the `encrypt` hook needs cryptsetup (Arch's `base` does not bring it)
    if encrypted && !list.iter().any(|p| p == "cryptsetup") {
        list.push("cryptsetup".into());
    }
    let (picked, unknown) = packages::detected(pk, hw);
    let labels: Vec<&str> = picked.iter().map(|(l, _)| *l).collect();
    b.note(
        "plan.note.detected",
        &[&if labels.is_empty() {
            "-".to_string()
        } else {
            labels.join(", ")
        }],
    );
    for u in unknown {
        b.note("plan.note.unknown_detection", &[u]);
    }
    for (name, why) in &pk.excluded {
        b.note(why.note_key(), &[name]);
    }
    let mut pkg_block = String::from("PACKAGES=(\n");
    for chunk in list.chunks(8) {
        pkg_block.push_str(&format!("  {}\n", chunk.join(" ")));
    }
    pkg_block.push(')');
    b.cmd(pkg_block);
    // pacman says nothing while it downloads if its output goes to a file too: how much there is, every few seconds
    let wait = t.t("plan.say.downloading");
    b.cmd(format!("echo {}", sq(&wait)));
    b.cmd("( while sleep 5; do printf '\\r   %s MB ' \"$(du -sm /mnt/var/cache/pacman/pkg 2>/dev/null | cut -f1)\"; done ) & progress=$!");
    b.cmd("trap 'kill $progress 2>/dev/null || true' EXIT");
    b.cmd("pacstrap -K -C /run/wabi/pacman.conf /mnt \"${PACKAGES[@]}\"");
    b.cmd("kill $progress 2>/dev/null || true; trap - EXIT");
    b.note("plan.note.target_repos", &[]);
    b.cmd("sed -i '/^Architecture/d' /mnt/etc/pacman.conf");
    b.cmd("sed -i \"/^\\[options\\]/a Architecture = x86_64${CPU_LEVEL:+ x86_64_$CPU_LEVEL}\" /mnt/etc/pacman.conf");
    b.cmd("{");
    b.cmd("  [ -z \"$CPU_LEVEL\" ] || printf '\\n[cachyos-%s]\\nInclude = /etc/pacman.d/cachyos-%s-mirrorlist\\n' \"$CPU_LEVEL\" \"$CPU_LEVEL\"");
    b.cmd("  printf '\\n[cachyos]\\nInclude = /etc/pacman.d/cachyos-mirrorlist\\n'");
    // signed: our package brings the key (packaging/keyring)
    b.cmd(format!("  printf '\\n[wabi]\\nServer = {WABI_STORE}\\n'"));
    b.cmd("} >> /mnt/etc/pacman.conf");
    // the USB's list was made now: with today's date, pacman would take the online one, older, as already seen
    b.cmd("touch -d 2020-01-01 /mnt/var/lib/pacman/sync/wabi.db");

    // ---------- 8 · fstab ----------
    b.step("plan.s.fstab");
    b.cmd("genfstab -U /mnt >> /mnt/etc/fstab");
    if hibernate {
        b.cmd("echo '/swap/swapfile none swap defaults 0 0' >> /mnt/etc/fstab");
    }

    // ---------- 9 · system: language, keyboard, time, name, zram ----------
    b.step("plan.s.system");
    let loc = sq(&a.language);
    b.cmd(format!(
        "sed -i \"s/^#\\(en_US.UTF-8 UTF-8\\)/\\1/; s/^#\\({} UTF-8\\)/\\1/\" /mnt/etc/locale.gen",
        a.language.replace('.', "\\.")
    ));
    b.chroot("locale-gen");
    b.cmd(format!("printf 'LANG=%s\\n' {loc} > /mnt/etc/locale.conf"));
    b.file(
        "/etc/X11/xorg.conf.d/00-keyboard.conf",
        "644",
        &format!(
            "Section \"InputClass\"\n    Identifier \"system-keyboard\"\n    MatchIsKeyboard \"on\"\n    Option \"XkbLayout\" \"{xkb_layout}\"\n    Option \"XkbVariant\" \"{xkb_variant}\"\nEndSection"
        ),
    );
    b.cmd(format!(
        "ln -sf {} /mnt/etc/localtime",
        sq(&format!("/usr/share/zoneinfo/{}", a.system.timezone))
    ));
    if windows.is_none() {
        b.chroot("hwclock --systohc");
    } else {
        b.note("plan.note.no_hwclock", &[]);
    }
    b.cmd(format!("printf '%s\\n' {} > /mnt/etc/hostname", sq(&a.system.hostname)));
    b.file(
        "/etc/hosts",
        "644",
        &format!(
            "127.0.0.1 localhost\n::1       localhost\n127.0.1.1 {}.localdomain {}",
            a.system.hostname, a.system.hostname
        ),
    );
    b.file(
        "/etc/systemd/zram-generator.conf",
        "644",
        "[zram0]\nzram-size = min(ram / 2, 8192)\ncompression-algorithm = zstd\nswap-priority = 100",
    );
    b.file(
        "/etc/sysctl.d/99-wabi-zram.conf",
        "644",
        "vm.swappiness = 180\nvm.page-cluster = 0",
    );
    if hibernate {
        b.file(
            "/etc/systemd/sleep.conf.d/wabi.conf",
            "644",
            "[Sleep]\nHibernateDelaySec=2h",
        );
        b.file(
            "/etc/systemd/logind.conf.d/wabi.conf",
            "644",
            "[Login]\nHandleLidSwitch=suspend-then-hibernate",
        );
    }

    // ---------- 10 · user ----------
    b.step("plan.s.users");
    b.cmd(format!("USERNAME={}", sq(user)));
    b.chroot("useradd -m -G wheel -s /bin/bash \"$USERNAME\"");
    b.cmd("printf '%s:%s\\n' \"$USERNAME\" \"$WABI_PASSWORD\" | arch-chroot /mnt chpasswd");
    b.chroot("passwd --lock root");
    b.file("/etc/sudoers.d/10-wheel", "440", "%wheel ALL=(ALL:ALL) ALL");
    if matches!(target, Target::Reinstall { .. }) {
        b.note("plan.note.chown_home", &[]);
        b.chroot("chown -R \"$USERNAME:$USERNAME\" \"/home/$USERNAME\"");
    }
    b.chroot(&format!(
        "runuser -u \"$USERNAME\" -- env LANG={} xdg-user-dirs-update",
        sq(&a.language)
    ));
    // straight into Wabi, which opens locked (greetd; scripts/wabi-autologin); without a password it unlocks with Enter
    b.note("plan.note.autologin", &[]);
    b.chroot("env SUDO_USER=\"$USERNAME\" wabi-autologin on");

    // ---------- 11 · Wabi preferences ----------
    b.step("plan.s.preferences");
    b.note("plan.note.identity", &[]);
    b.file("/etc/wabi-release", "644", &format!("{OS_NAME} {}", version()));
    b.cmd("ln -sf /usr/share/wabisabi-shell/os-release /mnt/etc/os-release");
    b.cmd("sed -i '/^\\[options\\]/a NoExtract = etc/os-release' /mnt/etc/pacman.conf");
    b.note("plan.note.preferences", &[]);
    let mut conf = format!(
        "language={}\nweek_start=sunday\nclock=24h\nlock={}\nxkb_layout={xkb_layout}\nhibernate={hibernate}",
        a.ui_language(),
        if a.user.no_password_login { "no-password" } else { "password" },
    );
    if !xkb_variant.is_empty() {
        conf.push_str(&format!("\nxkb_variant={xkb_variant}"));
    }
    b.file("/etc/wabi.conf", "644", &conf);
    b.file(
        "/etc/environment.d/50-wabi.conf",
        "644",
        "QT_QPA_PLATFORMTHEME=qt6ct",
    );
    b.file(
        "/etc/profile.d/wabi-env.sh",
        "644",
        "export QT_QPA_PLATFORMTHEME=qt6ct",
    );

    // ---------- 12 · bootloader and snapshots ----------
    b.step("plan.s.bootloader");
    b.note("plan.note.verify_vm", &[]);
    // limine-mkinitcpio-hook already did it all while installing (the program, the kernel and its entry): this only checks
    // it, so a boot that would not start is known now and not after restarting
    b.cmd("[ -s /mnt/boot/EFI/limine/limine_x64.efi ] || { echo 'Limine is not in the EFI partition' >&2; exit 1; }");
    b.cmd("grep -q 'linux-cachyos' /mnt/boot/limine.conf || arch-chroot /mnt limine-update");
    b.cmd("grep -q 'linux-cachyos' /mnt/boot/limine.conf || { echo 'the kernel is not in the boot menu' >&2; exit 1; }");
    // the systems that were already there, after Wabi; with them the menu waits until one is chosen (alone, it goes straight in)
    b.note("plan.note.other_systems", &[]);
    b.cmd("boot_entry() { printf '\\n/%s\\n    protocol: efi\\n    path: guid(%s):/%s\\n' \"$1\" \"$(blkid -s PARTUUID -o value \"$2\")\" \"$3\" >> /mnt/boot/limine.conf; sed -i 's/^timeout: 0/timeout: no/' /mnt/boot/limine.conf; }");
    if let Some(we) = windows.and_then(|(d, _)| disk::windows_efi(d)) {
        b.cmd(format!("boot_entry Windows {} EFI/Microsoft/Boot/bootmgfw.efi", sq(&we.path)));
    }
    b.cmd("other_linux() {");
    b.cmd("  local p f name m=/run/wabi/esp; mkdir -p \"$m\"");
    b.cmd("  for p in $(lsblk -rno PATH,PARTTYPE \"$DISK\" | awk '$2 == \"c12a7328-f81f-11d2-ba4b-00a0c93ec93b\" {print $1}'); do");
    b.cmd("    [ \"$p\" != \"$EFI\" ] && mount -o ro \"$p\" \"$m\" || continue");
    b.cmd("    for f in EFI/limine/limine_x64.efi EFI/systemd/systemd-bootx64.efi EFI/GRUB/grubx64.efi; do");
    b.cmd("      [ -f \"$m/$f\" ] || continue");
    b.cmd("      name=$(sed -n 's|^/+\\{0,1\\}\\([^/+].*\\)|\\1|p' \"$m/limine.conf\" 2>/dev/null | head -n1)");
    b.cmd("      boot_entry \"${name:-Linux}\" \"$p\" \"$f\"; break");
    b.cmd("    done");
    b.cmd("    umount \"$m\"");
    b.cmd("  done");
    b.cmd("}");
    b.cmd("other_linux || echo 'other systems skipped' >&2");
    // its name for people (limine-entry-tool knows it by its kernel-id, not by its name) and the look of the desktop
    b.cmd("sed -i 's|^\\( *\\)//linux-cachyos$|\\1//Normal|' /mnt/boot/limine.conf");
    b.chroot("wabi-boot-theme factory");
    b.cmd("systemctl --root=/mnt enable \"wabi-boot-theme@$USERNAME.path\"");
    b.step("plan.s.snapper");
    b.chroot("snapper --no-dbus -c root create-config /");
    b.chroot("snapper --no-dbus -c root set-config NUMBER_LIMIT=5 NUMBER_LIMIT_IMPORTANT=5 TIMELINE_CREATE=no");
    b.chroot(&format!(
        "snapper --no-dbus -c root create --description {}",
        sq(&format!("{OS_NAME} {}", version()))
    ));

    // ---------- 13 · services ----------
    b.step("plan.s.services");
    let mut services = vec![
        "NetworkManager",
        "ufw",
        "systemd-timesyncd",
        "power-profiles-daemon",
        "snapper-cleanup.timer",
        "limine-snapper-sync.service",
    ];
    if hw.bluetooth {
        services.insert(1, "bluetooth");
    }
    b.cmd(format!("systemctl --root=/mnt enable {}", services.join(" ")));
    b.cmd("sed -i 's/^ENABLED=.*/ENABLED=yes/' /mnt/etc/ufw/ufw.conf");

    // ---------- 14 · network of the live system ----------
    b.step("plan.s.network");
    if a.network.wifi_ssid.is_empty() {
        b.note("plan.note.net_copy", &[]);
    } else {
        b.note("plan.note.net_copy_wifi", &[&a.network.wifi_ssid]);
    }
    b.cmd("if [ -d /etc/NetworkManager/system-connections ]; then cp -a /etc/NetworkManager/system-connections/. /mnt/etc/NetworkManager/system-connections/; fi");

    // ---------- 15 · Windows clock ----------
    if let Some((_, win)) = windows {
        b.step("plan.s.windows_clock");
        windows_clock(&mut b, hw, &win.path, user, t);
    }

    // ---------- 16 · browsers ----------
    b.step("plan.s.browsers");
    let aur: Vec<&str> = a
        .software
        .browsers
        .iter()
        .filter_map(|x| packages::aur_for(x))
        .collect();
    b.note("plan.note.browsers_repo", &[]);
    if aur.is_empty() {
        b.raw_comment(&t.t("plan.note.no_aur"));
    } else {
        b.note("plan.note.aur_first_boot", &[&aur.join(" ")]);
        b.file("/var/lib/wabi/aur-pending", "644", &aur.join("\n"));
    }

    // ---------- 17 · finish ----------
    b.step("plan.s.finish");
    b.cmd("[ ! -f /run/wabi/install.log ] || install -Dm600 /run/wabi/install.log /mnt/var/log/wabi-install.log");
    b.cmd("sync");
    b.cmd("umount -R /mnt");
    if encrypted {
        b.cmd("cryptsetup close cryptroot");
    }
    b.note("plan.note.reboot", &[]);

    let mut header = Vec::new();
    header.extend(t.tf("plan.header", &[&version_name()]).lines().map(String::from));
    if hw.simulated {
        header.push(t.t("plan.header_fake_hw"));
    }
    Ok(Plan { header, steps: b.steps })
}

/// Reading of the Windows registry (always from a COPY of the hive) and the clock fix.
/// It never writes the registry: at most it leaves a .reg for the user to double-click.
fn windows_clock(b: &mut Builder, hw: &Hardware, win_part: &str, user: &str, t: &I18n) {
    let reg_name = t.t("win.reg_filename");
    let txt_name = t.t("win.txt_filename");
    let known_utc = hw.windows.utc_clock;
    let write_txt = |b: &mut Builder| {
        b.file(&format!("/home/{user}/{txt_name}"), "644", &t.t("win.clock_txt"));
        b.chroot(&format!(
            "chown \"$USERNAME:$USERNAME\" {}",
            sq(&format!("/home/{user}/{txt_name}"))
        ));
    };
    if known_utc == Some(true) {
        b.note("plan.note.win_utc_ok", &[]);
        return;
    }
    let reg_content = "Windows Registry Editor Version 5.00\\r\\n\\r\\n[HKEY_LOCAL_MACHINE\\\\SYSTEM\\\\CurrentControlSet\\\\Control\\\\TimeZoneInformation]\\r\\n\"RealTimeIsUniversal\"=dword:00000001\\r\\n";
    let reg_file = format!(
        "printf '{reg_content}' > \"$WIN_MNT/Users/Public/Desktop/\"{}",
        sq(&reg_name)
    );
    b.note("plan.note.win_read_only", &[]);
    b.cmd(format!("WIN={}", sq(win_part)));
    // a function: if Windows cannot be read (BitLocker, damaged) the fix is skipped, the installation goes on
    b.cmd("windows_clock() {");
    b.cmd("WIN_MNT=/run/wabi/windows; WORK=$(mktemp -d)");
    b.cmd("mkdir -p \"$WIN_MNT\" && mount -t ntfs3 -o ro \"$WIN\" \"$WIN_MNT\" || return 0");
    // read from a copy of the hive, never from the original
    b.cmd("cp \"$WIN_MNT/Windows/System32/config/SYSTEM\" \"$WORK/SYSTEM\" || { umount \"$WIN_MNT\"; return 0; }");
    b.cmd("reged -x \"$WORK/SYSTEM\" 'HKEY_LOCAL_MACHINE\\SYSTEM' 'ControlSet001\\Control\\TimeZoneInformation' \"$WORK/tz.reg\" >/dev/null || true");
    b.cmd("reged -x \"$WORK/SYSTEM\" 'HKEY_LOCAL_MACHINE\\SYSTEM' 'ControlSet001\\Control\\Session Manager\\Power' \"$WORK/power.reg\" >/dev/null || true");
    b.cmd("WIN_UTC=no; grep -qi '\"RealTimeIsUniversal\"=dword:00000001' \"$WORK/tz.reg\" && WIN_UTC=yes");
    b.cmd("WIN_BUSY=no");
    b.cmd("grep -qi '\"HiberbootEnabled\"=dword:00000001' \"$WORK/power.reg\" && WIN_BUSY=yes   # Fast Startup");
    b.cmd("[ \"$(head -c 4 \"$WIN_MNT/hiberfil.sys\" 2>/dev/null)\" = hibr ] && WIN_BUSY=yes   # hibernated");
    b.cmd("umount \"$WIN_MNT\"");
    b.cmd("if [ \"$WIN_UTC\" = no ]; then");
    // the text always goes into the user's home; the .reg only if Windows is fully off
    let mut inner = Builder {
        t,
        steps: vec![PlanStep {
            title: String::new(),
            lines: Vec::new(),
        }],
    };
    write_txt(&mut inner);
    // no indentation: a heredoc terminator must be at the start of its line
    for l in inner.steps.remove(0).lines {
        b.cmd(l);
    }
    let busy_known = hw.windows.fast_startup == Some(true) || hw.windows.hibernated == Some(true);
    if !busy_known {
        b.cmd("  if [ \"$WIN_BUSY\" = no ]; then");
        b.cmd("    mount -t ntfs3 -o rw \"$WIN\" \"$WIN_MNT\" && {");
        b.cmd("      mkdir -p \"$WIN_MNT/Users/Public/Desktop\"");
        b.cmd(format!("      {reg_file}"));
        b.cmd("      umount \"$WIN_MNT\"");
        b.cmd("    }");
        b.cmd("  fi");
    }
    b.cmd("fi");
    b.cmd("rm -rf \"$WORK\"");
    b.cmd("}");
    b.cmd("windows_clock || echo 'Windows clock fix skipped' >&2");
}

pub fn summary_target_key(target: &Target) -> &'static str {
    match target {
        Target::WholeDisk { .. } => "sum.disk.whole",
        Target::Gap { erase: None, .. } => "sum.disk.gap",
        Target::Gap { erase: Some(_), .. } => "sum.disk.erase",
        Target::Shrink { .. } => "sum.disk.shrink",
        Target::Reinstall { .. } => "sum.disk.reinstall",
    }
}

pub fn mode_of(target: &Target) -> DiskMode {
    match target {
        Target::WholeDisk { .. } => DiskMode::WholeDisk,
        Target::Gap { .. } => DiskMode::FreeSpace,
        Target::Shrink { .. } => DiskMode::Shrink,
        Target::Reinstall { .. } => DiskMode::Reinstall,
    }
}
