#!/bin/bash
# Build RetroArch 1.22.2 (e4221d4456fb1ef21f0aecd7c5d5c8ae65fde26f) with the
# X8 direct 32bpp sdl_rs90 video driver (patches/retroarch-1.22.2-x8-direct.patch).
#
# Inputs:
#   X8_RA_SRC          RetroArch source tree copied from the Buildroot build dir
#                      (libretro-retroarch-e4221d...) with the X8 patch applied
#                      and already configured/compiled at least once, e.g.
#                      /root/retroarch-x8-build-v2
#   X8_BUILDROOT_HOST_BIN  dynamic ARM musl toolchain from buildroot_x8
#                      output-e2e/host/bin (arm-linux-gcc/g++/strip)
#
# The patched sdl_rs90_gfx.c must be compiled without -flto (GCC 10.3 LTO
# ICEs on it); the remaining objects keep Buildroot's LTO flags.
set -euo pipefail

RA_SRC=${X8_RA_SRC:-/root/retroarch-x8-build-v2}
HOST_BIN=${X8_BUILDROOT_HOST_BIN:-/root/buildroot_x8/output-e2e/host/bin}
CC=${X8_RA_CC:-$HOST_BIN/arm-linux-gcc}
CXX=${X8_RA_CXX:-$HOST_BIN/arm-linux-g++}
STRIP=${X8_RA_STRIP:-$HOST_BIN/arm-linux-strip}

for f in "$CC" "$CXX" "$STRIP" "$RA_SRC/Makefile.miyoo" "$RA_SRC/gfx/drivers/sdl_rs90_gfx.c"; do
    [ -e "$f" ] || { echo "missing input: $f" >&2; exit 1; }
done

cd "$RA_SRC"
VARS="GCW0_CC=$CC GCW0_CXX=$CXX GCW0_STRIP=$STRIP"
make -f Makefile.miyoo $VARS info 2>/dev/null > /tmp/ra_info.txt || true
CFLAGS=$(sed -n 's/^CFLAGS: //p' /tmp/ra_info.txt)
DEFINES=$(sed -n 's/^DEFINES: //p' /tmp/ra_info.txt)
if [ -z "$CFLAGS" ] || [ -z "$DEFINES" ]; then
    echo "failed to query RetroArch build flags (Makefile.miyoo info)" >&2
    exit 1
fi
mkdir -p obj-unix/release/gfx/drivers
CFLAGS_NO_LTO=${CFLAGS//-flto/}
$CC $CFLAGS_NO_LTO $DEFINES -c -o obj-unix/release/gfx/drivers/sdl_rs90_gfx.o gfx/drivers/sdl_rs90_gfx.c
rm -f retroarch
make -f Makefile.miyoo -j4 $VARS
ls -l retroarch
md5sum retroarch
