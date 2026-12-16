#!/bin/bash
# Build the X8 userspace runtime and deploy tree from source:
#   zlib 1.3.1, libpng 1.6.43, freetype 2.13.2, SDL 1.2.15 (X8 patch +
#   OSS audio), SDL_ttf 2.0.11, GMenu2X_X8, cross-toolchain runtime libs
#   and the DejaVuSans font.
# Outputs: out/deploy/{bin/busybox,lib,usr/lib,usr/share,mnt/gmenu2x/gmenu2x}
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT_DIR=$(cd "$HERE/.." && pwd)

BUILD=${X8_RUNTIME_WORK_DIR:-/tmp/x8-runtime-build}
DL=${X8_SOURCE_CACHE:-$HOME/.cache/x8-sources}
SYSROOT=${X8_SYSROOT:-$BUILD/sysroot}
DEPLOY=${X8_DEPLOY_DIR:-$ROOT_DIR/out/deploy}
CROSS_COMPILE=${X8_CROSS_COMPILE:-arm-linux-gnueabi-}
JOBS=${X8_JOBS:-$(nproc)}
GMENU2X_SRC=${X8_GMENU2X_SRC:-$ROOT_DIR/GMenu2X_X8}
BUSYBOX_BIN=${X8_BUSYBOX_BIN:-$ROOT_DIR/out/busybox/busybox}
FONT=${X8_FONT:-/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf}

SDL_PATCH="$GMENU2X_SRC/patches/sdl-1.2.15-x8-nokeyboard.patch"
[ -f "$SDL_PATCH" ] || { echo "missing SDL patch: $SDL_PATCH" >&2; exit 1; }
[ -d "$GMENU2X_SRC/data/platform/x8" ] || { echo "invalid GMenu2X_X8 source: $GMENU2X_SRC" >&2; echo "run 'git submodule update --init GMenu2X_X8' or set X8_GMENU2X_SRC" >&2; exit 1; }
[ -f "$FONT" ] || { echo "missing font: $FONT (install fonts-dejavu-core or set X8_FONT)" >&2; exit 1; }
command -v "${CROSS_COMPILE}gcc" >/dev/null || { echo "cross compiler not found: ${CROSS_COMPILE}gcc" >&2; exit 1; }
command -v autoreconf >/dev/null || { echo "autoreconf not found (install autoconf automake libtool)" >&2; exit 1; }

cross_libdir=${X8_CROSS_LIBDIR:-}
if [ -z "$cross_libdir" ]; then
    cross_lib="${CROSS_COMPILE}gcc -print-file-name=libc.so.6"
    cross_libdir=$(dirname "$($cross_lib)")
fi

fetch() {
    local url=$1 file=$2 hash=$3
    mkdir -p "$DL"
    if [ ! -f "$DL/$file" ]; then
        echo "==> downloading $file"
        curl -fL --retry 3 -o "$DL/$file.part" "$url"
        mv "$DL/$file.part" "$DL/$file"
    fi
    echo "$hash  $DL/$file" | sha256sum -c - >/dev/null || {
        echo "checksum mismatch for $DL/$file" >&2; exit 1;
    }
}

fetch https://www.libsdl.org/release/SDL-1.2.15.tar.gz SDL-1.2.15-official.tar.gz d6d316a793e5e348155f0dd93b979798933fb98aa1edebcc108829d6474aad00
fetch https://www.libsdl.org/projects/SDL_ttf/release/SDL_ttf-2.0.11.tar.gz SDL_ttf-2.0.11.tar.gz 2021ed55cd7c78c5197d655d354a495d812f7951e11e1caf1c9937896eb24c3c
fetch https://download.savannah.gnu.org/releases/freetype/freetype-2.13.2.tar.xz freetype-2.13.2.tar.xz 12991c4e55c506dd7f9b765933e62fd2be2e06d421505d7950a132e4f1bb484d
fetch https://download.sourceforge.net/libpng/libpng-1.6.43.tar.gz libpng-1.6.43.tar.gz fecc95b46cf05e8e3fc8a414750e0ba5aad00d89e9fdf175e94ff041caf1a03a
fetch https://zlib.net/fossils/zlib-1.3.1.tar.gz zlib-1.3.1.tar.gz 9a93b2b7dfdac77ceba5a558a580e74667dd6fede4585b91eefb60f03b72df23

rm -rf "$BUILD"
mkdir -p "$BUILD/src" "$BUILD/logs"
SRC="$BUILD/src"
case "$SYSROOT" in
    ""|"/"|"/root"|"/home"|"/usr") echo "refusing unsafe sysroot path: $SYSROOT" >&2; exit 1 ;;
esac
rm -rf "$SYSROOT"
mkdir -p "$SYSROOT"

tar -xzf "$DL/zlib-1.3.1.tar.gz" -C "$SRC"
tar -xzf "$DL/libpng-1.6.43.tar.gz" -C "$SRC"
tar -xJf "$DL/freetype-2.13.2.tar.xz" -C "$SRC"
tar -xzf "$DL/SDL-1.2.15-official.tar.gz" -C "$SRC"
tar -xzf "$DL/SDL_ttf-2.0.11.tar.gz" -C "$SRC"
mv "$SRC/SDL_ttf-release-2.0.11" "$SRC/SDL_ttf-2.0.11"

fail() { echo "ERROR: $1 failed; log tail ($2):" >&2; tail -50 "$2" >&2; exit 1; }

# --- zlib ---
echo "==> zlib 1.3.1"
cd "$SRC/zlib-1.3.1"
LOG="$BUILD/logs/zlib.log"
CHOST=arm-linux-gnueabi CFLAGS="-O3 -D_LARGEFILE64_SOURCE=1 -DHAVE_HIDDEN" \
    LDFLAGS="-L$SYSROOT/usr/lib -Wl,-rpath,/usr/lib" \
    ./configure --prefix=/usr --libdir=/usr/lib >"$LOG" 2>&1 || fail "zlib configure" "$LOG"
grep -q '^CC=arm-linux-gnueabi-gcc' Makefile || { echo "zlib CC not set to arm-linux-gnueabi-gcc" >&2; grep '^CC=' Makefile >&2; exit 1; }
make -j"$JOBS" >>"$LOG" 2>&1 || fail "zlib build" "$LOG"
make install DESTDIR="$SYSROOT" >>"$LOG" 2>&1 || fail "zlib install" "$LOG"

# --- libpng ---
echo "==> libpng 1.6.43"
cd "$SRC/libpng-1.6.43"
LOG="$BUILD/logs/libpng.log"
PKG_CONFIG_PATH="$SYSROOT/usr/lib/pkgconfig" PKG_CONFIG_LIBDIR="$SYSROOT/usr/lib/pkgconfig" \
CPPFLAGS="-I$SYSROOT/usr/include" CFLAGS="-g -O2" \
LDFLAGS="-L$SYSROOT/usr/lib -Wl,-rpath,/usr/lib" \
    ./configure --host=arm-linux-gnueabi --prefix=/usr --disable-tools --disable-tests >"$LOG" 2>&1 || fail "libpng configure" "$LOG"
make -j"$JOBS" >>"$LOG" 2>&1 || fail "libpng build" "$LOG"
make install DESTDIR="$SYSROOT" >>"$LOG" 2>&1 || fail "libpng install" "$LOG"
[ -e "$SYSROOT/usr/lib/libpng16.so.16" ] || { echo "libpng shared library not installed" >&2; exit 1; }

# --- freetype ---
echo "==> freetype 2.13.2"
cd "$SRC/freetype-2.13.2"
LOG="$BUILD/logs/freetype.log"
CPPFLAGS="-I$SYSROOT/usr/include" CFLAGS="-g -O2" \
LDFLAGS="-L$SYSROOT/usr/lib -Wl,-rpath,/usr/lib" \
    ./configure --host=arm-linux-gnueabi --prefix=/usr \
        --without-zlib --without-bzip2 --without-png --without-harfbuzz --without-brotli >"$LOG" 2>&1 || fail "freetype configure" "$LOG"
make -j"$JOBS" >>"$LOG" 2>&1 || fail "freetype build" "$LOG"
make install DESTDIR="$SYSROOT" >>"$LOG" 2>&1 || fail "freetype install" "$LOG"

# freetype-config wrapper for SDL_ttf 2.0.11 (uses this sysroot prefix)
mkdir -p "$SYSROOT/usr/bin"
cat > "$SYSROOT/usr/bin/freetype-config" <<'EOF'
#!/bin/sh
prefix=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
includedir=${prefix}/include
libdir=${prefix}/lib
case "$1" in
  --version|--ftversion) echo "2.13.2" ;;
  --cflags) echo "-I${includedir}/freetype2" ;;
  --libs) echo "-L${libdir} -lfreetype" ;;
  --prefix) echo "${prefix}" ;;
  *) echo "usage: freetype-config [--cflags] [--libs] [--version]" >&2; exit 1 ;;
esac
EOF
chmod 755 "$SYSROOT/usr/bin/freetype-config"

# --- SDL 1.2.15 (X8 patch + OSS audio) ---
echo "==> SDL 1.2.15 (X8 patch + OSS audio)"
cd "$SRC/SDL-1.2.15"
sed -E 's#^--- .*/(src/[^[:space:]]+)#--- \1#' "$SDL_PATCH" | patch -p0 --batch -s
LOG="$BUILD/logs/sdl.log"
PATH="$SYSROOT/usr/bin:$PATH" \
CPPFLAGS="-I$SYSROOT/usr/include -I$SYSROOT/usr/include/freetype2 -I$SYSROOT/usr/include/libpng16" \
CFLAGS="-g -O2" LDFLAGS="-L$SYSROOT/usr/lib -Wl,-rpath,/usr/lib" \
    ./configure --host=arm-linux-gnueabi --prefix=/usr \
    --enable-audio --enable-oss --disable-alsa --disable-esd --disable-arts --disable-nas --disable-pulseaudio \
    --enable-dummyaudio --disable-diskaudio --disable-cdrom \
    --disable-video-x11 --disable-video-directfb --disable-video-svga --disable-video-vgl --disable-video-wscons \
    --disable-video-ps2gs --disable-video-ps3 --disable-video-photon --disable-video-cocoa --disable-video-carbon \
    --disable-video-xbios --disable-video-gem --disable-video-dga --disable-video-opengl --disable-nasm \
    --disable-altivec --enable-video-fbcon --enable-video-dummy --disable-rpath >"$LOG" 2>&1 || fail "SDL configure" "$LOG"
grep -q '^#define SDL_AUDIO_DRIVER_OSS 1' include/SDL_config.h || { echo "SDL OSS audio not enabled" >&2; exit 1; }
grep -q '^/\* #undef SDL_AUDIO_DISABLED \*/' include/SDL_config.h || { echo "SDL_AUDIO_DISABLED still set" >&2; exit 1; }
make -j"$JOBS" >>"$LOG" 2>&1 || fail "SDL build" "$LOG"
make install DESTDIR="$SYSROOT" >>"$LOG" 2>&1 || fail "SDL install" "$LOG"

# --- SDL_ttf 2.0.11 ---
echo "==> SDL_ttf 2.0.11"
cd "$SRC/SDL_ttf-2.0.11"
LOG="$BUILD/logs/sdl_ttf.log"
PATH="$SYSROOT/usr/bin:$PATH" \
CPPFLAGS="-I$SYSROOT/usr/include -I$SYSROOT/usr/include/SDL -I$SYSROOT/usr/include/freetype2 -I$SYSROOT/usr/include/libpng16" \
CFLAGS="-g -O2" LDFLAGS="-L$SYSROOT/usr/lib -Wl,-rpath,/usr/lib" \
    ./configure --host=arm-linux-gnueabi --prefix=/usr --disable-sdltest \
        --with-sdl-prefix="$SYSROOT/usr" --with-freetype-prefix="$SYSROOT/usr" >"$LOG" 2>&1 || fail "SDL_ttf configure" "$LOG"
make -j"$JOBS" libSDL_ttf.la >>"$LOG" 2>&1 || fail "SDL_ttf build" "$LOG"
make install-libLTLIBRARIES install-pkgconfigDATA install-libSDL_ttfincludeHEADERS DESTDIR="$SYSROOT" >>"$LOG" 2>&1 || fail "SDL_ttf install" "$LOG"

# --- GMenu2X_X8 ---
echo "==> GMenu2X_X8"
rm -rf "$BUILD/gmenu2x"
cp -a "$GMENU2X_SRC" "$BUILD/gmenu2x"
chmod -R u+w "$BUILD/gmenu2x"
rm -rf "$BUILD/gmenu2x/.git"
cd "$BUILD/gmenu2x"
export PATH="$SYSROOT/usr/bin:$PATH"
export SDL_CONFIG="$SYSROOT/usr/bin/sdl-config"
export CPPFLAGS="-I$SYSROOT/usr/include -I$SYSROOT/usr/include/SDL -I$SYSROOT/usr/include/freetype2 -I$SYSROOT/usr/include/libpng16"
export CFLAGS="-g -O2"
export LDFLAGS="-L$SYSROOT/usr/lib -Wl,-rpath,/usr/lib -Wl,-rpath-link,$SYSROOT/usr/lib"
LOG="$BUILD/logs/gmenu2x.log"
autoreconf -fi >"$BUILD/logs/gmenu2x-autoreconf.log" 2>&1 || fail "GMenu2X autoreconf" "$BUILD/logs/gmenu2x-autoreconf.log"
./configure --host=arm-linux-gnueabi --enable-platform=x8 --prefix=/usr \
    --disable-inotify --disable-cpufreq >"$LOG" 2>&1 || fail "GMenu2X configure" "$LOG"
make -j"$JOBS" >>"$LOG" 2>&1 || fail "GMenu2X build" "$LOG"
[ -x "$BUILD/gmenu2x/src/gmenu2x" ] || { echo "GMenu2X binary not built" >&2; exit 1; }

# --- Assemble deploy tree ---
echo "==> assembling deploy tree: $DEPLOY"
case "$DEPLOY" in
    ""|"/"|"/root"|"/home") echo "refusing unsafe deploy path: $DEPLOY" >&2; exit 1 ;;
esac
rm -rf "$DEPLOY"
mkdir -p "$DEPLOY"/bin "$DEPLOY"/lib "$DEPLOY"/usr/lib \
    "$DEPLOY"/usr/share/fonts/truetype/dejavu "$DEPLOY"/usr/share/gmenu2x "$DEPLOY"/mnt/gmenu2x

# Shared libraries built in the sysroot (dereference soname symlinks)
for spec in \
    "libSDL-1.2.so.0" "libSDL_ttf-2.0.so.0" "libfreetype.so.6" "libpng16.so.16" "libz.so.1"; do
    [ -e "$SYSROOT/usr/lib/$spec" ] || { echo "missing sysroot library: $spec" >&2; exit 1; }
    cp -L "$SYSROOT/usr/lib/$spec" "$DEPLOY/usr/lib/$spec"
done

# Cross-toolchain C/C++ runtime for /lib
for lib in ld-linux.so.3 libc.so.6 libm.so.6 libdl.so.2 libpthread.so.0 libgcc_s.so.1 libstdc++.so.6; do
    p="$cross_libdir/$lib"
    if [ ! -e "$p" ]; then
        p=$(${CROSS_COMPILE}gcc -print-file-name="$lib")
    fi
    [ -f "$p" ] || { echo "missing cross runtime library: $lib (looked in $cross_libdir)" >&2; exit 1; }
    cp -L "$p" "$DEPLOY/lib/$lib"
done
chmod 755 "$DEPLOY/lib/ld-linux.so.3" "$DEPLOY/lib/libc.so.6"
chmod 644 "$DEPLOY/lib"/lib*.so.*
chmod 644 "$DEPLOY/usr/lib"/lib*.so.*

# BusyBox built by build-busybox.sh
if [ -f "$BUSYBOX_BIN" ]; then
    install -m 755 "$BUSYBOX_BIN" "$DEPLOY/bin/busybox"
else
    echo "WARNING: BusyBox binary not found at $BUSYBOX_BIN; run build-busybox.sh or set X8_BUSYBOX_BIN" >&2
fi

# Font
install -m 644 "$FONT" "$DEPLOY/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"

# GMenu2X data (same layout as `make install` for platform x8 / 800x480)
cp -a "$BUILD/gmenu2x/data/translations" "$DEPLOY/usr/share/gmenu2x/"
cp -a "$BUILD/gmenu2x/data/about.txt" "$DEPLOY/usr/share/gmenu2x/"
mkdir -p "$DEPLOY/usr/share/gmenu2x/skins"
cp -a "$BUILD/gmenu2x/data/skins/800x480/." "$DEPLOY/usr/share/gmenu2x/skins/"
cp -a "$BUILD/gmenu2x/data/platform/x8/." "$DEPLOY/usr/share/gmenu2x/"
install -m 755 "$BUILD/gmenu2x/src/gmenu2x" "$DEPLOY/mnt/gmenu2x/gmenu2x"

( cd "$DEPLOY" && find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS )
echo "RUNTIME_BUILD_OK"
ls -lh "$DEPLOY/mnt/gmenu2x/gmenu2x" "$DEPLOY/usr/lib/"*.so.*
