#!/bin/bash
# Build the complete X8 firmware from repository submodules/sources:
#   U-Boot (uboot_x8) -> kernel (kernel_x8) -> BusyBox -> runtime/deploy
#   (SDL/GMenu2X) -> rootfs (ext4/tar) -> SD image.
# Everything is written under out/ (override with X8_*_OUT_DIR variables).
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)

echo "===== X8 build: U-Boot ====="
[ "${X8_SKIP_UBOOT:-0}" = 1 ] || bash "$HERE/build-uboot.sh"

echo "===== X8 build: kernel ====="
[ "${X8_SKIP_KERNEL:-0}" = 1 ] || bash "$HERE/build-kernel.sh"

echo "===== X8 build: BusyBox ====="
[ "${X8_SKIP_BUSYBOX:-0}" = 1 ] || bash "$HERE/build-busybox.sh"

echo "===== X8 build: runtime/deploy ====="
[ "${X8_SKIP_RUNTIME:-0}" = 1 ] || bash "$HERE/build-runtime.sh"

echo "===== X8 build: rootfs ====="
[ "${X8_SKIP_ROOTFS:-0}" = 1 ] || bash "$HERE/build-rootfs.sh"

echo "===== X8 build: SD image ====="
[ "${X8_SKIP_SD:-0}" = 1 ] || bash "$HERE/build-sd-image.sh"

echo "ALL_BUILD_OK"
