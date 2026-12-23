#!/usr/bin/env bash
# Plan de instalación de Wabi 0.1.0 · Ensō: los comandos exactos, en orden. Lo corre wabi-installer --real desde un USB en vivo.
# La contraseña no aparece: se pasa en $WABI_PASSWORD.
# El hardware viene de un archivo de prueba, no del equipo real.
set -Eeuo pipefail
trap 'echo "!! line $LINENO: $BASH_COMMAND" >&2' ERR

# ===== 1. Comprobaciones y variables =====
echo; echo '[1/19] Comprobaciones y variables'
[ -d /sys/firmware/efi ] || { echo 'not booted in UEFI mode' >&2; exit 1; }
[ -d /run/archiso ] || { echo 'must run from a live USB (Wabi or Arch)' >&2; exit 1; }
WABI_REPO=${WABI_REPO:-/run/wabi/repo}
ls "$WABI_REPO"/wabisabi-shell-*.pkg.tar.zst >/dev/null || { echo "no Wabi package in $WABI_REPO" >&2; exit 1; }
: "${WABI_PASSWORD:?the installer passes the password here, never on the command line}"
DISK='/dev/nvme0n1'

# ===== 2. Disco: particiones =====
echo; echo '[2/19] Disco: particiones'
# Se achica /dev/nvme0n1p3 (queda de 280 GiB) y se conservan sus archivos. Se comprueba primero sin cambiar nada.
# Se recrea la entrada de la tabla con el mismo inicio, tipo, nombre e id para que Windows la siga encontrando.
ntfsresize --no-action --size 300646662144 '/dev/nvme0n1p3'
printf 'y\n' | ntfsresize --size 300646662144 '/dev/nvme0n1p3'
sgdisk -d 3 "$DISK"
sgdisk -n 3:567296:587769855 -t 3:ebd0a0a2-b9e5-4433-87c0-68b6b72699c7 -c 3:'Basic data partition' -u 3:bbbbbbbb-0000-4000-8000-000000000003 "$DISK"
sgdisk -n 5:587769856:591964159 -t 5:ef00 -c 5:WABI-EFI "$DISK"
sgdisk -n 6:591964160:839428095 -t 6:8304 -c 6:WABI "$DISK"
partprobe "$DISK" && udevadm settle
EFI='/dev/nvme0n1p5'
ROOT='/dev/nvme0n1p6'

# ===== 3. Cifrado =====
echo; echo '[3/19] Cifrado'
# Cifrado LUKS2 con la contraseña del usuario (por la entrada estándar, nunca en un argumento).
printf '%s' "$WABI_PASSWORD" | cryptsetup luksFormat --type luks2 --batch-mode --key-file=- "$ROOT"
printf '%s' "$WABI_PASSWORD" | cryptsetup open --key-file=- "$ROOT" cryptroot
BTRFS_DEV=/dev/mapper/cryptroot
LUKS_UUID=$(cryptsetup luksUUID "$ROOT")

# ===== 4. Sistema de archivos btrfs =====
echo; echo '[4/19] Sistema de archivos btrfs'
mkfs.fat -F32 -n WABI "$EFI"
mkfs.btrfs -f -L WABI "$BTRFS_DEV"
mount "$BTRFS_DEV" /mnt
btrfs subvolume create /mnt/@
btrfs subvolume create /mnt/@home
btrfs subvolume create /mnt/@swap
umount /mnt

# ===== 5. Montaje =====
echo; echo '[5/19] Montaje'
mount -o noatime,compress=zstd:3,subvol=@ "$BTRFS_DEV" /mnt
mkdir -p /mnt/home /mnt/boot
mount -o noatime,compress=zstd:3,subvol=@home "$BTRFS_DEV" /mnt/home
mount -o umask=0077 "$EFI" /mnt/boot
# Archivo de intercambio de 15360 MiB (tamaño de la RAM) en su propio subvolumen @swap, para hibernar.
mkdir -p /mnt/swap
mount -o noatime,subvol=@swap "$BTRFS_DEV" /mnt/swap
rm -f /mnt/swap/swapfile
btrfs filesystem mkswapfile --size 15360M --uuid clear /mnt/swap/swapfile
RESUME_OFFSET=$(btrfs inspect-internal map-swapfile -r /mnt/swap/swapfile)

# ===== 6. Ajustes previos (arranque, teclado, initramfs) =====
echo; echo '[6/19] Ajustes previos (arranque, teclado, initramfs)'
# Se escriben antes de instalar para que los ganchos de Limine y mkinitcpio los encuentren al instalar el kernel.
mkdir -p /mnt/etc/default /mnt/etc/mkinitcpio.conf.d
cat > /mnt/etc/default/limine <<WABI_EOF
TARGET_OS_NAME="WabiSabi OS"
ESP_PATH="/boot"
KERNEL_CMDLINE[default]+="cryptdevice=UUID=${LUKS_UUID}:cryptroot root=/dev/mapper/cryptroot rootflags=subvol=@ rw rootfstype=btrfs zswap.enabled=0 quiet resume=/dev/mapper/cryptroot resume_offset=${RESUME_OFFSET}"
BOOT_ORDER="*, *fallback, Snapshots"
WABI_EOF
install -Dm644 /dev/stdin /mnt/etc/mkinitcpio.conf.d/wabi.conf <<'WABI_EOF'
HOOKS=(base udev autodetect microcode modconf kms keyboard keymap consolefont block encrypt resume filesystems)
WABI_EOF
install -Dm644 /dev/stdin /mnt/etc/vconsole.conf <<'WABI_EOF'
KEYMAP=la-latin1
XKBLAYOUT=latam
WABI_EOF
printf 'timeout: 0\ndefault_entry: 2\ninterface_branding: WabiSabi OS\n' > /mnt/boot/limine.conf
install -Dm644 /dev/stdin /mnt/etc/limine-snapper-sync.conf <<'WABI_EOF'
LIMIT_USAGE_PERCENT=85
EXCLUDE_SNAPSHOT_ENTRIES="Windows*, windows*"
RESTORE_METHOD=replace
SNAPSHOT_FORMAT_CHOICE=2
WABI_EOF

# ===== 7. Repositorios (CachyOS y Wabi) =====
echo; echo '[7/19] Repositorios (CachyOS y Wabi)'
echo 'Buscando los servidores más rápidos…'
if command -v reflector >/dev/null && timeout 90 reflector --protocol https --age 12 --latest 20 --fastest 6 --threads 6 --download-timeout 5 --save /run/wabi/mirrorlist >/dev/null 2>&1 && grep -q '^Server' /run/wabi/mirrorlist; then cp /run/wabi/mirrorlist /etc/pacman.d/mirrorlist; fi
# El repo de CachyOS va después de los de Arch: de ahí salen solo el kernel, el arranque, yay y Brave, y no reemplaza nada de Arch.
# [wabi] es la carpeta del USB con nuestro paquete.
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

# ===== 8. Paquetes (pacstrap) =====
echo; echo '[8/19] Paquetes (pacstrap)'
# Paquetes por hardware detectado: CPU AMD, GPU AMD, Laptop
# Fuera de esta instalación: wabi-installer (solo va en el USB de arranque)
PACKAGES=(
  base linux-firmware sudo zram-generator btrfs-progs mkinitcpio snapper snap-pac
  base-devel git fish bash micro 7zip fzf fastfetch
  btop ufw flatpak mpv ddcutil qt6ct adwaita-fonts noto-fonts
  noto-fonts-emoji amd-ucode mesa vulkan-radeon sof-firmware cachyos-keyring cachyos-mirrorlist cachyos-v3-mirrorlist
  cachyos-v4-mirrorlist linux-cachyos limine limine-mkinitcpio-hook limine-snapper-sync yay wabisabi-shell brave-bin
  firefox cryptsetup
)
echo 'Bajando Arch y Wabi: cerca de 1500 MB. Tarda unos minutos, según tu internet.'
( while sleep 5; do printf '\r   %s MB ' "$(du -sm /mnt/var/cache/pacman/pkg 2>/dev/null | cut -f1)"; done ) & progress=$!
trap 'kill $progress 2>/dev/null || true' EXIT
pacstrap -K -C /run/wabi/pacman.conf /mnt "${PACKAGES[@]}"
kill $progress 2>/dev/null || true; trap - EXIT
# El sistema nuevo se actualiza de los mismos lugares: Arch, CachyOS y, para Wabi, su propia tienda.
sed -i '/^Architecture/d' /mnt/etc/pacman.conf
sed -i "/^\[options\]/a Architecture = x86_64${CPU_LEVEL:+ x86_64_$CPU_LEVEL}" /mnt/etc/pacman.conf
{
  [ -z "$CPU_LEVEL" ] || printf '\n[cachyos-%s]\nInclude = /etc/pacman.d/cachyos-%s-mirrorlist\n' "$CPU_LEVEL" "$CPU_LEVEL"
  printf '\n[cachyos]\nInclude = /etc/pacman.d/cachyos-mirrorlist\n'
  printf '\n[wabi]\nServer = https://github.com/CSagasDev/wabisabi-packages/releases/download/x86_64\n'
} >> /mnt/etc/pacman.conf
touch -d 2020-01-01 /mnt/var/lib/pacman/sync/wabi.db

# ===== 9. fstab =====
echo; echo '[9/19] fstab'
genfstab -U /mnt >> /mnt/etc/fstab
echo '/swap/swapfile none swap defaults 0 0' >> /mnt/etc/fstab

# ===== 10. Idioma, teclado, hora, nombre y zram =====
echo; echo '[10/19] Idioma, teclado, hora, nombre y zram'
sed -i "s/^#\(en_US.UTF-8 UTF-8\)/\1/; s/^#\(es_GT\.UTF-8 UTF-8\)/\1/" /mnt/etc/locale.gen
arch-chroot /mnt locale-gen
printf 'LANG=%s\n' 'es_GT.UTF-8' > /mnt/etc/locale.conf
install -Dm644 /dev/stdin /mnt/etc/X11/xorg.conf.d/00-keyboard.conf <<'WABI_EOF'
Section "InputClass"
    Identifier "system-keyboard"
    MatchIsKeyboard "on"
    Option "XkbLayout" "latam"
    Option "XkbVariant" ""
EndSection
WABI_EOF
ln -sf '/usr/share/zoneinfo/America/Guatemala' /mnt/etc/localtime
# Con Windows NO se escribe el reloj de hardware: Windows lo usa en hora local.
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
install -Dm644 /dev/stdin /mnt/etc/systemd/sleep.conf.d/wabi.conf <<'WABI_EOF'
[Sleep]
HibernateDelaySec=2h
WABI_EOF
install -Dm644 /dev/stdin /mnt/etc/systemd/logind.conf.d/wabi.conf <<'WABI_EOF'
[Login]
HandleLidSwitch=suspend-then-hibernate
WABI_EOF

# ===== 11. Usuario =====
echo; echo '[11/19] Usuario'
USERNAME='maria'
arch-chroot /mnt useradd -m -G wheel -s /bin/bash "$USERNAME"
printf '%s:%s\n' "$USERNAME" "$WABI_PASSWORD" | arch-chroot /mnt chpasswd
arch-chroot /mnt passwd --lock root
install -Dm440 /dev/stdin /mnt/etc/sudoers.d/10-wheel <<'WABI_EOF'
%wheel ALL=(ALL:ALL) ALL
WABI_EOF
arch-chroot /mnt runuser -u "$USERNAME" -- env LANG='es_GT.UTF-8' xdg-user-dirs-update
# Entra directo a Wabi, que abre bloqueado (greetd). Sin contraseña, el bloqueo se quita con Enter (servicio PAM wabi-no-password, viene en wabisabi-shell).
arch-chroot /mnt env SUDO_USER="$USERNAME" wabi-autologin on

# ===== 12. Preferencias de Wabi y entorno =====
echo; echo '[12/19] Preferencias de Wabi y entorno'
# El sistema se presenta como WabiSabi OS, basado en Arch. Con /etc/wabi-release Wabi sabe que está en su propia distro.
install -Dm644 /dev/stdin /mnt/etc/wabi-release <<'WABI_EOF'
WabiSabi OS 0.1.0
WABI_EOF
ln -sf /usr/share/wabisabi-shell/os-release /mnt/etc/os-release
sed -i '/^\[options\]/a NoExtract = etc/os-release' /mnt/etc/pacman.conf
# Claves en inglés. De fábrica, para todos los países: semana desde el domingo y reloj de 24 h (se cambian en Ajustes). hibernate todavía no lo lee nadie. QT_QPA_PLATFORMTHEME=qt6ct también para la sesión de Hyprland.
install -Dm644 /dev/stdin /mnt/etc/wabi.conf <<'WABI_EOF'
language=es
week_start=sunday
clock=24h
lock=password
xkb_layout=latam
hibernate=true
WABI_EOF
install -Dm644 /dev/stdin /mnt/etc/environment.d/50-wabi.conf <<'WABI_EOF'
QT_QPA_PLATFORMTHEME=qt6ct
WABI_EOF
install -Dm644 /dev/stdin /mnt/etc/profile.d/wabi-env.sh <<'WABI_EOF'
export QT_QPA_PLATFORMTHEME=qt6ct
WABI_EOF

# ===== 13. Arranque (Limine) =====
echo; echo '[13/19] Arranque (Limine)'
# Limine y el kernel se instalaron en el paso de los paquetes (limine-mkinitcpio-hook). Aquí solo se comprueba que el equipo va a arrancar.
[ -s /mnt/boot/EFI/limine/limine_x64.efi ] || { echo 'Limine is not in the EFI partition' >&2; exit 1; }
grep -q 'linux-cachyos' /mnt/boot/limine.conf || arch-chroot /mnt limine-update
grep -q 'linux-cachyos' /mnt/boot/limine.conf || { echo 'the kernel is not in the boot menu' >&2; exit 1; }
# Los otros sistemas del disco van después de Wabi: Windows y los Linux que ya estaban (Omarchy, por ejemplo). Solo se lee su partición de arranque, nunca se escribe en ella.
boot_entry() { printf '\n/%s\n    protocol: efi\n    path: guid(%s):/%s\n' "$1" "$(blkid -s PARTUUID -o value "$2")" "$3" >> /mnt/boot/limine.conf; sed -i 's/^timeout: 0/timeout: no/' /mnt/boot/limine.conf; }
boot_entry Windows '/dev/nvme0n1p1' EFI/Microsoft/Boot/bootmgfw.efi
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

# ===== 14. Copias del sistema (snapper) =====
echo; echo '[14/19] Copias del sistema (snapper)'
arch-chroot /mnt snapper --no-dbus -c root create-config /
arch-chroot /mnt snapper --no-dbus -c root set-config NUMBER_LIMIT=5 NUMBER_LIMIT_IMPORTANT=5 TIMELINE_CREATE=no
arch-chroot /mnt snapper --no-dbus -c root create --description 'WabiSabi OS 0.1.0'

# ===== 15. Servicios =====
echo; echo '[15/19] Servicios'
systemctl --root=/mnt enable NetworkManager bluetooth ufw systemd-timesyncd power-profiles-daemon snapper-cleanup.timer limine-snapper-sync.service
sed -i 's/^ENABLED=.*/ENABLED=yes/' /mnt/etc/ufw/ufw.conf

# ===== 16. Red del sistema en vivo =====
echo; echo '[16/19] Red del sistema en vivo'
# Se copian al sistema nuevo las conexiones del sistema en vivo, incluida la red Casa.
if [ -d /etc/NetworkManager/system-connections ]; then cp -a /etc/NetworkManager/system-connections/. /mnt/etc/NetworkManager/system-connections/; fi

# ===== 17. Reloj de Windows (solo lectura del registro) =====
echo; echo '[17/19] Reloj de Windows (solo lectura del registro)'
# El registro de Windows se lee SOLO de una copia del archivo, con el disco montado en solo lectura. Nunca se escribe en él.
WIN='/dev/nvme0n1p3'
windows_clock() {
WIN_MNT=/run/wabi/windows; WORK=$(mktemp -d)
mkdir -p "$WIN_MNT" && mount -t ntfs3 -o ro "$WIN" "$WIN_MNT" || return 0
cp "$WIN_MNT/Windows/System32/config/SYSTEM" "$WORK/SYSTEM" || { umount "$WIN_MNT"; return 0; }
reged -x "$WORK/SYSTEM" 'HKEY_LOCAL_MACHINE\SYSTEM' 'ControlSet001\Control\TimeZoneInformation' "$WORK/tz.reg" >/dev/null || true
reged -x "$WORK/SYSTEM" 'HKEY_LOCAL_MACHINE\SYSTEM' 'ControlSet001\Control\Session Manager\Power' "$WORK/power.reg" >/dev/null || true
WIN_UTC=no; grep -qi '"RealTimeIsUniversal"=dword:00000001' "$WORK/tz.reg" && WIN_UTC=yes
WIN_BUSY=no
grep -qi '"HiberbootEnabled"=dword:00000001' "$WORK/power.reg" && WIN_BUSY=yes   # Fast Startup
[ "$(head -c 4 "$WIN_MNT/hiberfil.sys" 2>/dev/null)" = hibr ] && WIN_BUSY=yes   # hibernated
umount "$WIN_MNT"
if [ "$WIN_UTC" = no ]; then
install -Dm644 /dev/stdin /mnt/home/maria/arreglar-reloj-windows.txt <<'WABI_EOF'
Windows y Wabi no se ponen de acuerdo con la hora: al cambiar de uno a otro, el reloj se desfasa.
Para arreglarlo, en Windows haz doble clic en el archivo «Wabi - arreglar reloj.reg» del Escritorio público
y acepta. Si no está ahí, abre una terminal de administrador en Windows y ejecuta:

  reg add "HKLM\SYSTEM\CurrentControlSet\Control\TimeZoneInformation" /v RealTimeIsUniversal /t REG_DWORD /d 1 /f

Si Windows tiene activado el Inicio rápido, desactívalo antes (Panel de control > Opciones de energía).
WABI_EOF
arch-chroot /mnt chown "$USERNAME:$USERNAME" '/home/maria/arreglar-reloj-windows.txt'
  if [ "$WIN_BUSY" = no ]; then
    mount -t ntfs3 -o rw "$WIN" "$WIN_MNT" && {
      mkdir -p "$WIN_MNT/Users/Public/Desktop"
      printf 'Windows Registry Editor Version 5.00\r\n\r\n[HKEY_LOCAL_MACHINE\\SYSTEM\\CurrentControlSet\\Control\\TimeZoneInformation]\r\n"RealTimeIsUniversal"=dword:00000001\r\n' > "$WIN_MNT/Users/Public/Desktop/"'Wabi - arreglar reloj.reg'
      umount "$WIN_MNT"
    }
  fi
fi
rm -rf "$WORK"
}
windows_clock || echo 'Windows clock fix skipped' >&2

# ===== 18. Navegadores =====
echo; echo '[18/19] Navegadores'
# Firefox (repos de Arch) y Brave (repo de CachyOS) ya van en la lista de paquetes.
# No se eligió Chrome: nada que bajar del AUR.

# ===== 19. Cierre =====
echo; echo '[19/19] Cierre'
[ ! -f /run/wabi/install.log ] || install -Dm600 /run/wabi/install.log /mnt/var/log/wabi-install.log
sync
umount -R /mnt
cryptsetup close cryptroot
# Terminado. Reinicia y quita el USB.
