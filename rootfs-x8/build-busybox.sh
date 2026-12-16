#!/bin/bash
# Build the static ARM BusyBox used by the X8 rootfs.
# Uses rootfs-x8/configs/busybox.config (BusyBox 1.36.1) and the upstream
# tarball from X8_SOURCE_CACHE (downloaded if missing).
# Outputs: out/busybox/busybox, busybox.config, SHA256SUMS.
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT_DIR=$(cd "$HERE/.." && pwd)

DL=${X8_SOURCE_CACHE:-$HOME/.cache/x8-sources}
WORK=${X8_BUSYBOX_WORK_DIR:-/tmp/x8-busybox-build}
OUT=${X8_BUSYBOX_OUT_DIR:-$ROOT_DIR/out/busybox}
CROSS_COMPILE=${X8_CROSS_COMPILE:-arm-linux-gnueabi-}
JOBS=${X8_JOBS:-$(nproc)}
CONFIG="$HERE/configs/busybox.config"

TARBALL=busybox-1.36.1.tar.bz2
URL=https://busybox.net/downloads/busybox-1.36.1.tar.bz2
SHA256=b8cc24c9574d809e7279c3be349795c5d5ceb6fdf19ca709f80cde50e47de314

command -v "${CROSS_COMPILE}gcc" >/dev/null || {
    echo "cross compiler not found: ${CROSS_COMPILE}gcc" >&2
    exit 1
}
mkdir -p "$DL"
if [ ! -f "$DL/$TARBALL" ]; then
    echo "==> downloading $URL"
    curl -fL --retry 3 -o "$DL/$TARBALL.part" "$URL"
    mv "$DL/$TARBALL.part" "$DL/$TARBALL"
fi
echo "$SHA256  $DL/$TARBALL" | sha256sum -c - >/dev/null || {
    echo "checksum mismatch for $DL/$TARBALL" >&2; exit 1;
}
[ -f "$CONFIG" ] || { echo "missing $CONFIG" >&2; exit 1; }

rm -rf "$WORK"
mkdir -p "$WORK" "$OUT"
tar -xjf "$DL/$TARBALL" -C "$WORK"
cd "$WORK/busybox-1.36.1"
cp "$CONFIG" .config
LOG="$WORK/build.log"
echo "==> BusyBox 1.36.1 (static ARM)"
make ARCH=arm CROSS_COMPILE="$CROSS_COMPILE" -j"$JOBS" >"$LOG" 2>&1 || {
    tail -60 "$LOG" >&2; exit 1;
}
[ -x busybox ] || { echo "BusyBox build did not produce ./busybox" >&2; exit 1; }
if ! file busybox | grep -q 'ELF 32-bit LSB executable, ARM'; then
    echo "unexpected BusyBox binary format:" >&2
    file busybox >&2
    exit 1
fi
grep -q '^CONFIG_STATIC=y' .config || { echo "BusyBox config is not static" >&2; exit 1; }

install -m 755 busybox "$OUT/busybox"
cp .config "$OUT/busybox.config"
( cd "$OUT" && sha256sum busybox busybox.config > SHA256SUMS )
echo "BUSYBOX_BUILD_OK"
ls -lh "$OUT/busybox"
cat "$OUT/SHA256SUMS"
