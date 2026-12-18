#!/bin/bash
# Build upstream MiyooCFW/gmenu2x (f11610a) with the minimal X8 patch.
#
# Inputs:
#   X8_SDK             musl SDK built by buildroot_x8 (x8_musl_sdk_defconfig)
#   X8_MIYOO_ROOTFS    extracted MiyooCFW 2.0 musl rootfs (shared libraries)
#   X8_GMENU2X_SRC     git checkout of MiyooCFW/gmenu2x at f11610a
#   X8_GMENU2X_PATCH   patches/gmenu2x-miyoo-x8.patch (default)
#   X8_GMENU2X_DIST    output directory for gmenu2x + skins/translations
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
SDK=${X8_SDK:-/root/arm-buildroot-linux-musleabi_sdk-buildroot}
ROOTFS=${X8_MIYOO_ROOTFS:-/root/miyoo-rootfs-musl}
SRC=${X8_GMENU2X_SRC:-/root/gmenu2x-miyoo-x8}
PATCH=${X8_GMENU2X_PATCH:-$HERE/patches/gmenu2x-miyoo-x8.patch}
OBJDIR=${X8_GMENU2X_OBJ:-/root/gmenu2x-x8-obj}
DISTDIR=${X8_GMENU2X_DIST:-/root/gmenu2x-x8-dist}
LINK_DIR=${X8_GMENU2X_LINK:-/tmp/musl-link}

if [ ! -f "$SRC/Makefile.miyoo" ]; then
    echo "missing gmenu2x source: $SRC" >&2
    exit 1
fi
if [ ! -d "$SDK/bin" ]; then
    echo "missing musl SDK: $SDK" >&2
    exit 1
fi
if [ ! -d "$ROOTFS/usr/lib" ]; then
    echo "missing MiyooCFW rootfs: $ROOTFS" >&2
    exit 1
fi

# Apply the minimal X8 patch once (idempotent for an already patched tree).
if ! grep -q 'bpp = 32;' "$SRC/src/platform/miyoo.h"; then
    (cd "$SRC" && patch -p1 -N < "$PATCH")
fi

rm -rf "$LINK_DIR"
mkdir -p "$LINK_DIR"
cd "$LINK_DIR"
for l in SDL-1.2.so.0 SDL_image-1.2.so.0 SDL_ttf-2.0.so.0 png16.so.16 freetype.so.6 jpeg.so.9 z.so.1 tslib.so.0; do
    ln -sf "$ROOTFS/usr/lib/$l" .
done
ln -sf SDL-1.2.so.0 libSDL.so
ln -sf SDL_image-1.2.so.0 libSDL_image.so
ln -sf SDL_ttf-2.0.so.0 libSDL_ttf.so
ln -sf png16.so.16 libpng16.so
ln -sf freetype.so.6 libfreetype.so
ln -sf z.so.1 libz.so

cd "$SRC"
make -f Makefile.miyoo -j4 \
  CC="$SDK/bin/arm-buildroot-linux-musleabi-gcc" \
  CXX="$SDK/bin/arm-buildroot-linux-musleabi-g++" \
  STRIP="$SDK/bin/arm-buildroot-linux-musleabi-strip" \
  SDL_CFLAGS="-I$SDK/arm-buildroot-linux-musleabi/sysroot/usr/include/SDL -D_GNU_SOURCE=1 -D_REENTRANT" \
  PKG_LIBS="-L$ROOTFS/usr/lib -L$ROOTFS/lib -Wl,-rpath,/usr/lib -Wl,-rpath-link,$ROOTFS/usr/lib -Wl,-rpath-link,$ROOTFS/lib -lpng -lSDL_ttf -lSDL_image -lSDL -lpthread -lm -ldl" \
  OBJDIR="$OBJDIR" DISTDIR="$DISTDIR" dist
ls -la "$DISTDIR/gmenu2x"
md5sum "$DISTDIR/gmenu2x"
