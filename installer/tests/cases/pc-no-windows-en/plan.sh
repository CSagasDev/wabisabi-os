#!/usr/bin/env bash
# Wabi 0.1.0 · Ensō installation plan: the exact commands, in order. wabi-installer --real runs it from a live USB.
# The password does not appear: it is passed in $WABI_PASSWORD.
# The hardware comes from a test file, not from the real computer.
set -Eeuo pipefail
trap 'echo "!! line $LINENO: $BASH_COMMAND" >&2' ERR

# ===== 1. Checks and variables =====
echo; echo '[1/18] Checks and variables'
[ -d /sys/firmware/efi ] || { echo 'not booted in UEFI mode' >&2; exit 1; }
[ -d /run/archiso ] || { echo 'must run from a live USB (Wabi or Arch)' >&2; exit 1; }
WABI_REPO=${WABI_REPO:-/run/wabi/repo}
ls "$WABI_REPO"/wabisabi-shell-*.pkg.tar.zst >/dev/null || { echo "no Wabi package in $WABI_REPO" >&2; exit 1; }
: "${WABI_PASSWORD:?the installer passes the password here, never on the command line}"
DISK='/dev/sda'

# ===== 2. Disk: partitions =====
echo; echo '[2/18] Disk: partitions'
# The WHOLE disk /dev/sda is erased.
sgdisk --zap-all "$DISK"
wipefs --all --force "$DISK"
sgdisk -n 1:0:+2G -t 1:ef00 -c 1:WABI-EFI "$DISK"
sgdisk -n 2:0:0 -t 2:8304 -c 2:WABI "$DISK"
partprobe "$DISK" && udevadm settle
EFI='/dev/sda1'
ROOT='/dev/sda2'

# ===== 3. Encryption =====
echo; echo '[3/18] Encryption'
# No encryption: btrfs directly on the partition.
BTRFS_DEV="$ROOT"

# ===== 4. btrfs file system =====
echo; echo '[4/18] btrfs file system'
mkfs.fat -F32 -n WABI "$EFI"
mkfs.btrfs -f -L WABI "$BTRFS_DEV"
mount "$BTRFS_DEV" /mnt
btrfs subvolume create /mnt/@
btrfs subvolume create /mnt/@home
umount /mnt

# ===== 5. Mounting =====
echo; echo '[5/18] Mounting'
mount -o noatime,compress=zstd:3,subvol=@ "$BTRFS_DEV" /mnt
mkdir -p /mnt/home /mnt/boot
mount -o noatime,compress=zstd:3,subvol=@home "$BTRFS_DEV" /mnt/home
mount -o umask=0077 "$EFI" /mnt/boot

# ===== 6. Early settings (boot, keyboard, initramfs) =====
echo; echo '[6/18] Early settings (boot, keyboard, initramfs)'
# Written before installing so the Limine and mkinitcpio hooks find them when the kernel is installed.
ROOT_UUID=$(blkid -s UUID -o value "$ROOT")
mkdir -p /mnt/etc/default /mnt/etc/mkinitcpio.conf.d
cat > /mnt/etc/default/limine <<WABI_EOF
TARGET_OS_NAME="WabiSabi OS"
ESP_PATH="/boot"
KERNEL_CMDLINE[default]+="root=UUID=${ROOT_UUID} rootflags=subvol=@ rw rootfstype=btrfs zswap.enabled=0 quiet"
BOOT_ORDER="*, *fallback, Snapshots"
WABI_EOF
install -Dm644 /dev/stdin /mnt/etc/mkinitcpio.conf.d/wabi.conf <<'WABI_EOF'
HOOKS=(base udev autodetect microcode modconf kms keyboard keymap consolefont block filesystems)
WABI_EOF
install -Dm644 /dev/stdin /mnt/etc/vconsole.conf <<'WABI_EOF'
KEYMAP=us
XKBLAYOUT=us
WABI_EOF
printf 'timeout: 0\ndefault_entry: 2\ninterface_branding: WabiSabi OS\n' > /mnt/boot/limine.conf
install -Dm644 /dev/stdin /mnt/etc/limine-snapper-sync.conf <<'WABI_EOF'
LIMIT_USAGE_PERCENT=85
EXCLUDE_SNAPSHOT_ENTRIES="Windows*, windows*"
RESTORE_METHOD=replace
SNAPSHOT_FORMAT_CHOICE=2
WABI_EOF

# ===== 7. Repositories (CachyOS and Wabi) =====
echo; echo '[7/18] Repositories (CachyOS and Wabi)'
echo 'Looking for the fastest servers…'
if command -v reflector >/dev/null && timeout 90 reflector --protocol https --age 12 --latest 20 --fastest 6 --threads 6 --download-timeout 5 --save /run/wabi/mirrorlist >/dev/null 2>&1 && grep -q '^Server' /run/wabi/mirrorlist; then cp /run/wabi/mirrorlist /etc/pacman.d/mirrorlist; fi
# The CachyOS repo goes after Arch's: only the kernel, the boot, yay and Brave come from it, and it replaces nothing of Arch.
# [wabi] is the folder of the USB with our package.
pacman-key --recv-keys F3B607488DB35A47 --keyserver keyserver.ubuntu.com
pacman-key --lsign-key F3B607488DB35A47
CPU_LEVEL=$(/lib/ld-linux-x86-64.so.2 --help | sed -n 's/^ *x86-64-\(v[34]\) (supported.*/\1/p' | head -n1)
mkdir -p /run/wabi
repo-add -q "$WABI_REPO/wabi.db.tar.gz" "$WABI_REPO"/*.pkg.tar.zst
sed '/^Architecture/d' /etc/pacman.conf | sed "/^\[options\]/a Architecture = x86_64${CPU_LEVEL:+ x86_64_$CPU_LEVEL}" > /run/wabi/pacman.conf
{
  [ -z "$CPU_LEVEL" ] || printf '\n[cachyos-%s]\nServer = https://mirror.cachyos.org/repo/x86_64_%s/$repo\n' "$CPU_LEVEL" "$CPU_LEVEL"
  printf '\n[cachyos]\nServer = https://mirror.cachyos.org/repo/x86_64/$repo\n'
  printf '\n[wabi]\nSigLevel = Optional TrustAll\nServer = file://%s\n' "$WABI_REPO"
} >> /run/wabi/pacman.conf

# ===== 8. Packages (pacstrap) =====
echo; echo '[8/18] Packages (pacstrap)'
# Packages for the detected hardware: CPU Intel, GPU NVIDIA RTX20+/GTX16
# Left out of this installation: wabi-installer (live USB only)
PACKAGES=(
  base linux-firmware sudo zram-generator btrfs-progs mkinitcpio snapper snap-pac
  base-devel git fish bash micro 7zip fzf fastfetch
  btop ufw flatpak mpv ddcutil qt6ct adwaita-fonts noto-fonts
  noto-fonts-emoji intel-ucode nvidia-open-dkms nvidia-utils linux-cachyos-headers cachyos-keyring cachyos-mirrorlist cachyos-v3-mirrorlist
  cachyos-v4-mirrorlist linux-cachyos limine limine-mkinitcpio-hook limine-snapper-sync yay wabisabi-shell firefox
)
echo 'Downloading Arch and Wabi: about 1500 MB. It takes a few minutes, depending on your internet.'
( while sleep 5; do printf '\r   %s MB ' "$(du -sm /mnt/var/cache/pacman/pkg 2>/dev/null | cut -f1)"; done ) & progress=$!
trap 'kill $progress 2>/dev/null || true' EXIT
pacstrap -K -C /run/wabi/pacman.conf /mnt "${PACKAGES[@]}"
kill $progress 2>/dev/null || true; trap - EXIT
# The new system updates itself from the same places: Arch, CachyOS and, for Wabi, its own store.
sed -i '/^Architecture/d' /mnt/etc/pacman.conf
sed -i "/^\[options\]/a Architecture = x86_64${CPU_LEVEL:+ x86_64_$CPU_LEVEL}" /mnt/etc/pacman.conf
{
  [ -z "$CPU_LEVEL" ] || printf '\n[cachyos-%s]\nInclude = /etc/pacman.d/cachyos-%s-mirrorlist\n' "$CPU_LEVEL" "$CPU_LEVEL"
  printf '\n[cachyos]\nInclude = /etc/pacman.d/cachyos-mirrorlist\n'
  printf '\n[wabi]\nServer = https://github.com/CSagasDev/wabisabi-packages/releases/download/x86_64\n'
} >> /mnt/etc/pacman.conf
touch -d 2020-01-01 /mnt/var/lib/pacman/sync/wabi.db

# ===== 9. fstab =====
echo; echo '[9/18] fstab'
genfstab -U /mnt >> /mnt/etc/fstab

# ===== 10. Language, keyboard, time, name and zram =====
echo; echo '[10/18] Language, keyboard, time, name and zram'
sed -i "s/^#\(en_US.UTF-8 UTF-8\)/\1/; s/^#\(en_US\.UTF-8 UTF-8\)/\1/" /mnt/etc/locale.gen
arch-chroot /mnt locale-gen
printf 'LANG=%s\n' 'en_US.UTF-8' > /mnt/etc/locale.conf
install -Dm644 /dev/stdin /mnt/etc/X11/xorg.conf.d/00-keyboard.conf <<'WABI_EOF'
Section "InputClass"
    Identifier "system-keyboard"
    MatchIsKeyboard "on"
    Option "XkbLayout" "us"
    Option "XkbVariant" ""
EndSection
WABI_EOF
ln -sf '/usr/share/zoneinfo/America/New_York' /mnt/etc/localtime
arch-chroot /mnt hwclock --systohc
printf '%s\n' 'wabi' > /mnt/etc/hostname
install -Dm644 /dev/stdin /mnt/etc/hosts <<'WABI_EOF'
127.0.0.1 localhost
::1       localhost
127.0.1.1 wabi.localdomain wabi
WABI_EOF
install -Dm644 /dev/stdin /mnt/etc/systemd/zram-generator.conf <<'WABI_EOF'
[zram0]
zram-size = min(ram / 2, 8192)
compression-algorithm = zstd
swap-priority = 100
WABI_EOF
install -Dm644 /dev/stdin /mnt/etc/sysctl.d/99-wabi-zram.conf <<'WABI_EOF'
vm.swappiness = 180
vm.page-cluster = 0
WABI_EOF

# ===== 11. User =====
echo; echo '[11/18] User'
USERNAME='alex'
arch-chroot /mnt useradd -m -G wheel -s /bin/bash "$USERNAME"
printf '%s:%s\n' "$USERNAME" "$WABI_PASSWORD" | arch-chroot /mnt chpasswd
arch-chroot /mnt passwd --lock root
install -Dm440 /dev/stdin /mnt/etc/sudoers.d/10-wheel <<'WABI_EOF'
%wheel ALL=(ALL:ALL) ALL
WABI_EOF
arch-chroot /mnt runuser -u "$USERNAME" -- env LANG='en_US.UTF-8' xdg-user-dirs-update
# It enters straight into Wabi, which opens locked (greetd). Without a password, the lock opens with Enter (PAM service wabi-no-password, shipped in wabisabi-shell).
arch-chroot /mnt env SUDO_USER="$USERNAME" wabi-autologin on

# ===== 12. Wabi preferences and environment =====
echo; echo '[12/18] Wabi preferences and environment'
# The system introduces itself as WabiSabi OS, based on Arch. With /etc/wabi-release Wabi knows it is in its own distro.
install -Dm644 /dev/stdin /mnt/etc/wabi-release <<'WABI_EOF'
WabiSabi OS 0.1.0
WABI_EOF
ln -sf /usr/share/wabisabi-shell/os-release /mnt/etc/os-release
sed -i '/^\[options\]/a NoExtract = etc/os-release' /mnt/etc/pacman.conf
# Keys in English. Factory values for every country: week starts on Sunday, 24 h clock (changed in Settings). Nobody reads hibernate yet. QT_QPA_PLATFORMTHEME=qt6ct also for the Hyprland session.
install -Dm644 /dev/stdin /mnt/etc/wabi.conf <<'WABI_EOF'
language=en
week_start=sunday
clock=24h
lock=no-password
xkb_layout=us
hibernate=false
WABI_EOF
install -Dm644 /dev/stdin /mnt/etc/environment.d/50-wabi.conf <<'WABI_EOF'
QT_QPA_PLATFORMTHEME=qt6ct
WABI_EOF
install -Dm644 /dev/stdin /mnt/etc/profile.d/wabi-env.sh <<'WABI_EOF'
export QT_QPA_PLATFORMTHEME=qt6ct
WABI_EOF

# ===== 13. Boot (Limine) =====
echo; echo '[13/18] Boot (Limine)'
# Limine and the kernel were installed with the packages (limine-mkinitcpio-hook). Here it is only checked that the computer will start.
[ -s /mnt/boot/EFI/limine/limine_x64.efi ] || { echo 'Limine is not in the EFI partition' >&2; exit 1; }
grep -q 'linux-cachyos' /mnt/boot/limine.conf || arch-chroot /mnt limine-update
grep -q 'linux-cachyos' /mnt/boot/limine.conf || { echo 'the kernel is not in the boot menu' >&2; exit 1; }
# The other systems on the disk go after Wabi: Windows and any Linux already there (Omarchy, for example). Their boot partition is only read, never written.
boot_entry() { printf '\n/%s\n    protocol: efi\n    path: guid(%s):/%s\n' "$1" "$(blkid -s PARTUUID -o value "$2")" "$3" >> /mnt/boot/limine.conf; sed -i 's/^timeout: 0/timeout: no/' /mnt/boot/limine.conf; }
other_linux() {
  local p f name m=/run/wabi/esp; mkdir -p "$m"
  for p in $(lsblk -rno PATH,PARTTYPE "$DISK" | awk '$2 == "c12a7328-f81f-11d2-ba4b-00a0c93ec93b" {print $1}'); do
    [ "$p" != "$EFI" ] && mount -o ro "$p" "$m" || continue
    for f in EFI/limine/limine_x64.efi EFI/systemd/systemd-bootx64.efi EFI/GRUB/grubx64.efi; do
      [ -f "$m/$f" ] || continue
      name=$(sed -n 's|^/+\{0,1\}\([^/+].*\)|\1|p' "$m/limine.conf" 2>/dev/null | head -n1)
      boot_entry "${name:-Linux}" "$p" "$f"; break
    done
    umount "$m"
  done
}
other_linux || echo 'other systems skipped' >&2
sed -i 's|^\( *\)//linux-cachyos$|\1//Normal|' /mnt/boot/limine.conf
arch-chroot /mnt wabi-boot-theme factory
systemctl --root=/mnt enable "wabi-boot-theme@$USERNAME.path"

# ===== 14. System snapshots (snapper) =====
echo; echo '[14/18] System snapshots (snapper)'
arch-chroot /mnt snapper --no-dbus -c root create-config /
arch-chroot /mnt snapper --no-dbus -c root set-config NUMBER_LIMIT=5 NUMBER_LIMIT_IMPORTANT=5 TIMELINE_CREATE=no
arch-chroot /mnt snapper --no-dbus -c root create --description 'WabiSabi OS 0.1.0'

# ===== 15. Services =====
echo; echo '[15/18] Services'
systemctl --root=/mnt enable NetworkManager bluetooth ufw systemd-timesyncd power-profiles-daemon snapper-cleanup.timer limine-snapper-sync.service
sed -i 's/^ENABLED=.*/ENABLED=yes/' /mnt/etc/ufw/ufw.conf

# ===== 16. Network of the live system =====
echo; echo '[16/18] Network of the live system'
# The saved connections of the live system (if any) are copied to the new system.
if [ -d /etc/NetworkManager/system-connections ]; then cp -a /etc/NetworkManager/system-connections/. /mnt/etc/NetworkManager/system-connections/; fi

# ===== 17. Browsers =====
echo; echo '[17/18] Browsers'
# Firefox (Arch repos) and Brave (CachyOS repo) already go in the package list.
# Only in the AUR: google-chrome. It is noted in /var/lib/wabi/aur-pending; something that installs it on the first boot is still missing (meanwhile: yay -S google-chrome).
install -Dm644 /dev/stdin /mnt/var/lib/wabi/aur-pending <<'WABI_EOF'
google-chrome
WABI_EOF

# ===== 18. Finish =====
echo; echo '[18/18] Finish'
[ ! -f /run/wabi/install.log ] || install -Dm600 /run/wabi/install.log /mnt/var/log/wabi-install.log
sync
umount -R /mnt
# Done. Reboot and remove the USB.
