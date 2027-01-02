#!/bin/sh
# Ksucala ISO builder — Debian trixie + live-build.
#
# Usage:  sudo ./build.sh [output.iso]
# Needs:  live-build, debootstrap, xorriso, isolinux, syslinux-common,
#         grub-pc-bin, grub-efi-amd64-bin, mtools, dosfstools,
#         debian-archive-keyring, squashfs-tools
#         (on Debian/Ubuntu: sudo apt install live-build ...)
#
# The desktop configs are synced from the project (../config etc.) into
# the live user's /etc/skel at build time, so the ISO always matches the
# project. Only change inside the ISO: yazi -> ranger (yazi is not in
# Debian), in the copied sway config.
set -eu

cd "$(dirname "$0")"
PROJECT_DIR=$(cd .. && pwd)
OUTPUT=${1:-"$PROJECT_DIR/ksucala-amd64.hybrid.iso"}

if [ "$(id -u)" -ne 0 ]; then
    echo "live-build needs root: run with sudo" >&2
    exit 1
fi

echo "== Syncing desktop config into /etc/skel =="
SKEL=config/includes.chroot/etc/skel
rm -rf "$SKEL/.config" "$SKEL/.local"
mkdir -p "$SKEL/.config/ksucala" "$SKEL/.local/bin"
cp -r "$PROJECT_DIR/config/sway" "$PROJECT_DIR/config/waybar" \
      "$PROJECT_DIR/config/foot" "$PROJECT_DIR/config/fuzzel" \
      "$SKEL/.config/"
cp "$PROJECT_DIR/docs/keybindings.txt" "$SKEL/.config/ksucala/keybindings.txt"
cp "$PROJECT_DIR/assets/wallpaper.png" "$SKEL/.config/ksucala/wallpaper.png"
cp "$PROJECT_DIR/keyboard-map/keyboard_map.py" "$SKEL/.local/bin/keyboard_map.py"
chmod +x "$SKEL/.local/bin/keyboard_map.py"
# yazi is not packaged in Debian; use ranger inside the ISO only.
sed -i 's/foot -e yazi/foot -e ranger/' "$SKEL/.config/sway/config"


# live-build refuses to run if the proxy env vars disagree with apt's
# config; normalize the env to apt's value when one is configured.
if command -v apt-config >/dev/null 2>&1; then
    eval "$(apt-config shell _proxy Acquire::http::Proxy)"
    if [ -n "${_proxy:-}" ]; then
        export http_proxy="$_proxy" https_proxy="$_proxy"
        export HTTP_PROXY="$_proxy" HTTPS_PROXY="$_proxy"
        unset all_proxy ALL_PROXY
    fi
fi

# Firmware is listed explicitly in config/package-lists/ksucala.list.chroot;
# live-build's automatic firmware set is disabled because it pulls in
# firmware-b43-installer, whose postinst downloads firmware from the
# internet and fails the build in restricted networks.
# Drop any previous chroot/binary stages so config changes (renames,
# hooks, includes) always take effect; the package cache is kept.
# (Must run before "lb config": clean removes the config stage marker.)
lb clean || true

echo "== Configuring live-build (Debian trixie, amd64) =="
lb config \
    --mode debian \
    --distribution trixie \
    --architectures amd64 \
    --binary-images iso-hybrid \
    --bootloaders "syslinux,grub-efi" \
    --debian-installer none \
    --archive-areas "main contrib non-free non-free-firmware" \
    --mirror-bootstrap http://deb.debian.org/debian/ \
    --mirror-chroot http://deb.debian.org/debian/ \
    --mirror-binary http://deb.debian.org/debian/ \
    --apt-recommends false \
    --firmware-chroot false \
    --firmware-binary false \
    --memtest none \
    --win32-loader false \
    --initsystem systemd \
    --image-name ksucala \
    --iso-application "Ksucala" \
    --iso-volume "KSUCALA" \
    --bootappend-live "boot=live components username=ksucala hostname=ksucala locales=ja_JP.UTF-8 keyboard-layouts=jp timezone=Asia/Tokyo quiet"

echo "== Building ISO (this downloads >1GB and takes a while) =="
lb build

BUILT=$(ls -t ksucala-*.hybrid.iso ksucala-*.iso 2>/dev/null | head -1)
if [ -z "$BUILT" ]; then
    echo "Build finished but no ISO found" >&2
    exit 1
fi
cp -f "$BUILT" "$OUTPUT"
echo "== Done: $OUTPUT =="
ls -lh "$OUTPUT"
sha256sum "$OUTPUT"
