#!/bin/bash
# Build a complete X8 SD image with the proven layout:
#   sector 16 (8192 B): U-Boot SPL + ITB for X8 SD
#   p1: FAT32 X8BOOT, 1 MiB .. 1025 MiB (1024 MiB), zImage/DTB/extlinux
#   p2: ext4 X8ROOTFS, 1025 MiB .. 1345 MiB (320 MiB), built by build-rootfs.sh
# Requires: sfdisk, dosfstools (mkfs.vfat), mtools (mmd/mcopy), gzip.
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT_DIR=$(cd "$HERE/.." && pwd)
PROJECT_ROOT=$(cd "$ROOT_DIR/../.." && pwd)

ROOT_IMG=${X8_ROOTFS_IMG:-/mnt/c/PROJECTS/x80-research/artifacts/images/x8-rootfs-20261215/x8-rootfs.ext4}
UBOOT=${X8_UBOOT:-/mnt/c/PROJECTS/x80-research/artifacts/uboot-sd-80c00000/u-boot-sunxi-with-spl-x8-sd.bin}
BOOT_DIR=${X8_BOOT_DIR:-/mnt/c/PROJECTS/x80-research/artifacts/boot-linux/pwm-backlight-r28-1khz}
EXTLINUX=${X8_EXTLINUX:-/mnt/c/PROJECTS/x80-research/artifacts/boot-linux/sd-rootfs-20261214/extlinux.conf}
OUT_DIR=${X8_SD_OUT_DIR:-/mnt/c/PROJECTS/x80-research/artifacts/images/x8-sd-20261215}
WORK=${X8_SD_WORK_DIR:-/root/x8-sd-build}

P1_START=2048
P1_SECTORS=2097152
P2_START=2099200
P2_SECTORS=655360
TOTAL_SECTORS=$((P2_START + P2_SECTORS))

for f in "$ROOT_IMG" "$UBOOT" "$BOOT_DIR/zImage" "$BOOT_DIR/suniv-f1c100s-x8.dtb" "$EXTLINUX"; do
    [ -f "$f" ] || { echo "missing input: $f" >&2; exit 1; }
done
[ "$(stat -c%s "$ROOT_IMG")" -eq $((P2_SECTORS * 512)) ] || { echo "rootfs image size must be $((P2_SECTORS * 512)) bytes" >&2; exit 1; }

mkdir -p "$OUT_DIR" "$WORK"
P1="$WORK/p1.fat"
rm -f "$P1"
truncate -s $((P1_SECTORS * 512)) "$P1"
mkfs.vfat -F 32 -n X8BOOT "$P1" >/dev/null
mmd -i "$P1" ::/extlinux
mcopy -i "$P1" "$BOOT_DIR/zImage" ::/zImage
mcopy -i "$P1" "$BOOT_DIR/suniv-f1c100s-x8.dtb" ::/suniv-f1c100s-x8.dtb
mcopy -i "$P1" "$EXTLINUX" ::/extlinux/extlinux.conf

# Build/verify/compress on the local filesystem; /mnt/c may be slow (9p).
IMG="$WORK/x8-sd.img"
rm -f "$IMG"
truncate -s $((TOTAL_SECTORS * 512)) "$IMG"
cat > "$WORK/sfdisk.in" <<EOF
label: dos
unit: sectors
start=$P1_START, size=$P1_SECTORS, type=c, bootable
start=$P2_START, size=$P2_SECTORS, type=83
EOF
sfdisk --quiet --no-reread "$IMG" < "$WORK/sfdisk.in"

dd if="$UBOOT" of="$IMG" bs=512 seek=16 conv=notrunc,sparse status=none
dd if="$P1" of="$IMG" bs=512 seek="$P1_START" conv=notrunc,sparse status=none
dd if="$ROOT_IMG" of="$IMG" bs=512 seek="$P2_START" conv=notrunc,sparse status=none

# Verification of embedded regions.
uboot_size=$(stat -c%s "$UBOOT")
[ "$(dd if="$IMG" bs=1 skip=8192 count="$uboot_size" status=none | sha256sum | cut -d' ' -f1)" = "$(sha256sum "$UBOOT" | cut -d' ' -f1)" ]
[ "$(dd if="$IMG" bs=512 skip="$P1_START" count="$P1_SECTORS" status=none | sha256sum | cut -d' ' -f1)" = "$(sha256sum "$P1" | cut -d' ' -f1)" ]
[ "$(dd if="$IMG" bs=512 skip="$P2_START" count="$P2_SECTORS" status=none | sha256sum | cut -d' ' -f1)" = "$(sha256sum "$ROOT_IMG" | cut -d' ' -f1)" ]
e2fsck -fn "$ROOT_IMG" > "$WORK/e2fsck.txt"

sfdisk -d "$IMG" | sed "s#$IMG#x8-sd.img#" > "$WORK/sfdisk-layout.txt"
echo "FAT contents:"
mdir -i "$P1" ::/extlinux
mdir -i "$P1" ::/

gzip -9 -n -c "$IMG" > "$WORK/x8-sd.img.gz"
( cd "$WORK" && sha256sum x8-sd.img x8-sd.img.gz > "$OUT_DIR/SHA256SUMS" )
cp -f "$WORK/x8-sd.img" "$WORK/x8-sd.img.gz" "$WORK/sfdisk-layout.txt" "$WORK/e2fsck.txt" "$OUT_DIR/"
rm -f "$OUT_DIR/x8-boot.fat.old" 2>/dev/null || true
[ -f "$OUT_DIR/x8-boot.fat" ] && mv -f "$OUT_DIR/x8-boot.fat" "$WORK/x8-boot.fat.previous"
echo "SD_IMAGE_BUILD_OK"
echo "output: $OUT_DIR"
ls -lh "$OUT_DIR"
cat "$OUT_DIR/SHA256SUMS"
