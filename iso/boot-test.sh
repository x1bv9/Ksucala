#!/bin/sh
# Boot the ISO in QEMU (UEFI/OVMF), wait, and save screenshots.
# Usage: ./boot-test.sh [iso] [screenshot-dir] [wait-seconds]
set -eu

ISO=${1:-"$HOME/workspace/your_files/Ksucala.iso"}
OUT_DIR=${2:-"$(cd "$(dirname "$0")/.." && pwd)/docs"}
WAIT=${3:-90}
OVMF_CODE=${OVMF_CODE:-/usr/share/OVMF/OVMF_CODE_4M.fd}
OVMF_VARS_SRC=${OVMF_VARS_SRC:-/usr/share/OVMF/OVMF_VARS_4M.fd}

mkdir -p "$OUT_DIR"
VARS=$(mktemp /tmp/ksucala-ovmf-vars.XXXXXX.fd)
cp "$OVMF_VARS_SRC" "$VARS"
trap 'rm -f "$VARS"' EXIT

python3 - "$ISO" "$OUT_DIR" "$WAIT" "$OVMF_CODE" "$VARS" <<'PY'
import subprocess, sys, time

iso, out_dir, wait, code, vars_ = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4], sys.argv[5]
proc = subprocess.Popen(
    ["qemu-system-x86_64",
     "-machine", "q35", "-m", "2048", "-smp", "2",
     "-drive", f"if=pflash,format=raw,readonly=on,file={code}",
     "-drive", f"if=pflash,format=raw,file={vars_}",
     "-cdrom", iso,
     "-boot", "d",
     "-netdev", "user,id=net0", "-device", "e1000,netdev=net0",
     "-display", "none", "-monitor", "stdio"],
    stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, text=True)

def monitor(cmd):
    proc.stdin.write(cmd + "\n")
    proc.stdin.flush()

# The ISO auto-boots after 3s; pressing Enter a few times is a harmless
# fallback for the boot menu (and a no-op once the desktop is up).
elapsed = 0
while elapsed < min(wait, 30):
    time.sleep(6)
    elapsed += 6
    monitor("sendkey ret")
if wait > elapsed:
    time.sleep(wait - elapsed)
monitor(f"screendump {out_dir}/ksucala-boot.ppm")
time.sleep(2)
# Super+Enter: open a terminal to prove keyboard input works.
monitor("sendkey meta_l-ret")
time.sleep(4)
monitor(f"screendump {out_dir}/ksucala-boot-terminal.ppm")
time.sleep(2)
# Confirm /etc/os-release branding in the terminal.
for key in "c a t spc slash e t c slash o s minus r e l e a s e ret".split():
    monitor(f"sendkey {key}")
    time.sleep(0.15)
time.sleep(2)
monitor(f"screendump {out_dir}/ksucala-os-release.ppm")
time.sleep(2)
monitor("quit")
proc.wait(timeout=30)
print("screenshots saved")
PY

python3 - "$OUT_DIR" <<'PY'
import sys
from PIL import Image
for name in ("ksucala-boot", "ksucala-boot-terminal", "ksucala-os-release"):
    Image.open(f"{sys.argv[1]}/{name}.ppm").save(f"{sys.argv[1]}/{name}.png")
    print(f"{sys.argv[1]}/{name}.png")
PY
