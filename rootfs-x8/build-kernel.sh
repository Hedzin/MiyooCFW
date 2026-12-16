#!/bin/bash
# Build the X8 Linux 6.12 kernel (zImage + DTB) from the kernel_x8 submodule
# (or X8_KERNEL_SRC).
# Outputs: out/kernel/zImage, suniv-f1c100s-x8.dtb, kernel.config, SHA256SUMS.
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT_DIR=$(cd "$HERE/.." && pwd)

SRC=${X8_KERNEL_SRC:-$ROOT_DIR/kernel_x8}
WORK=${X8_KERNEL_WORK_DIR:-/tmp/x8-kernel-build}
OUT=${X8_KERNEL_OUT_DIR:-$ROOT_DIR/out/kernel}
DEFCONFIG=${X8_KERNEL_DEFCONFIG:-x8_defconfig}
CROSS_COMPILE=${X8_CROSS_COMPILE:-arm-linux-gnueabi-}
JOBS=${X8_JOBS:-$(nproc)}

[ -f "$SRC/Makefile" ] || {
    echo "missing kernel source: $SRC" >&2
    echo "run 'git submodule update --init kernel_x8' or set X8_KERNEL_SRC" >&2
    exit 1
}
command -v "${CROSS_COMPILE}gcc" >/dev/null || {
    echo "cross compiler not found: ${CROSS_COMPILE}gcc" >&2
    exit 1
}

rm -rf "$WORK"
mkdir -p "$WORK" "$OUT"
LOG="$WORK/build.log"

echo "==> Kernel: $DEFCONFIG ($SRC)"
make -C "$SRC" O="$WORK" ARCH=arm CROSS_COMPILE="$CROSS_COMPILE" "$DEFCONFIG" >"$LOG" 2>&1 || {
    tail -40 "$LOG" >&2; exit 1;
}
make -C "$SRC" O="$WORK" ARCH=arm CROSS_COMPILE="$CROSS_COMPILE" -j"$JOBS" zImage dtbs >>"$LOG" 2>&1 || {
    tail -60 "$LOG" >&2; exit 1;
}
ZIMAGE="$WORK/arch/arm/boot/zImage"
DTB="$WORK/arch/arm/boot/dts/allwinner/suniv-f1c100s-x8.dtb"
for f in "$ZIMAGE" "$DTB" "$WORK/.config"; do
    [ -s "$f" ] || { echo "missing kernel build output: $f" >&2; exit 1; }
done
magic=$(od -An -tx1 -j36 -N4 "$ZIMAGE" | tr -d ' \n')
[ "$magic" = "18286f01" ] || { echo "unexpected ARM zImage magic bytes: $magic" >&2; exit 1; }

cp "$ZIMAGE" "$OUT/zImage"
cp "$DTB" "$OUT/suniv-f1c100s-x8.dtb"
cp "$WORK/.config" "$OUT/kernel.config"
( cd "$OUT" && sha256sum zImage suniv-f1c100s-x8.dtb kernel.config > SHA256SUMS )
echo "KERNEL_BUILD_OK"
ls -lh "$OUT/zImage" "$OUT/suniv-f1c100s-x8.dtb"
cat "$OUT/SHA256SUMS"
