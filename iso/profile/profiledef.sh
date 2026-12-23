#!/usr/bin/env bash
# shellcheck disable=SC2034
# Wabi · the ISO (mkarchiso reads this). Only UEFI: the installer needs it.
iso_name="wabisabi-os"
iso_label="WABI_$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y%m)"
iso_publisher="WabiSabi OS"
iso_application="WabiSabi OS installer"
iso_version="%WABI_VERSION%"        # iso/build fills it in: 0.1.0-enso
install_dir="arch"
bootmodes=('uefi.grub')      # its menu can have a wallpaper and letters (grub/theme); systemd-boot's cannot
pacman_conf="pacman.conf"
airootfs_image_type="squashfs"
airootfs_image_tool_options=('-comp' 'zstd' '-Xcompression-level' '15' '-b' '1M')
file_permissions=(
  ["/etc/shadow"]="0:0:400"
  ["/root"]="0:0:750"
  ["/usr/local/bin/wabi-live"]="0:0:755"
  ["/usr/local/bin/wabi-installer"]="0:0:755"
)
