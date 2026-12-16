#!/bin/bash
# Build the X8 U-Boot payload from the uboot_x8 submodule (or X8_UBOOT_SRC).
# Outputs: out/uboot/u-boot-sunxi-with-spl.bin, u-boot.bin, u-boot-spl.bin,
#          u-boot.config, SHA256SUMS.
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT_DIR=$(cd "$HERE/.." && pwd)

SRC=${X8_UBOOT_SRC:-$ROOT_DIR/uboot_x8}
WORK=${X8_UBOOT_WORK_DIR:-/tmp/x8-uboot-build}
OUT=${X8_UBOOT_OUT_DIR:-$ROOT_DIR/out/uboot}
DEFCONFIG=${X8_UBOOT_DEFCONFIG:-x8_sd_defconfig}
CROSS_COMPILE=${X8_CROSS_COMPILE:-arm-linux-gnueabi-}
JOBS=${X8_JOBS:-$(nproc)}

[ -f "$SRC/Makefile" ] || {
    echo "missing U-Boot source: $SRC" >&2
    echo "run 'git submodule update --init uboot_x8' or set X8_UBOOT_SRC" >&2
    exit 1
}
command -v "${CROSS_COMPILE}gcc" >/dev/null || {
    echo "cross compiler not found: ${CROSS_COMPILE}gcc" >&2
    exit 1
}

rm -rf "$WORK"
mkdir -p "$WORK" "$OUT"
LOG="$WORK/build.log"

echo "==> U-Boot: $DEFCONFIG ($SRC)"
make -C "$SRC" O="$WORK" ARCH=arm CROSS_COMPILE="$CROSS_COMPILE" "$DEFCONFIG" >"$LOG" 2>&1 || {
    tail -40 "$LOG" >&2; exit 1;
}
make -C "$SRC" O="$WORK" ARCH=arm CROSS_COMPILE="$CROSS_COMPILE" -j"$JOBS" >>"$LOG" 2>&1 || {
    tail -60 "$LOG" >&2; exit 1;
}
for f in u-boot-sunxi-with-spl.bin u-boot.bin spl/u-boot-spl.bin .config; do
    [ -s "$WORK/$f" ] || { echo "missing U-Boot build output: $f" >&2; exit 1; }
done
magic=$(dd if="$WORK/u-boot-sunxi-with-spl.bin" bs=1 skip=4 count=8 status=none)
[ "$magic" = "eGON.BT0" ] || { echo "unexpected eGON magic: $magic" >&2; exit 1; }

cp "$WORK/u-boot-sunxi-with-spl.bin" "$OUT/u-boot-sunxi-with-spl.bin"
cp "$WORK/u-boot.bin" "$OUT/u-boot.bin"
cp "$WORK/spl/u-boot-spl.bin" "$OUT/u-boot-spl.bin"
cp "$WORK/.config" "$OUT/u-boot.config"
( cd "$OUT" && sha256sum u-boot-sunxi-with-spl.bin u-boot.bin u-boot-spl.bin u-boot.config > SHA256SUMS )
echo "UBOOT_BUILD_OK"
ls -lh "$OUT/u-boot-sunxi-with-spl.bin"
cat "$OUT/SHA256SUMS"
