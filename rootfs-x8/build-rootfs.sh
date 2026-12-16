#!/bin/bash
# Assemble the X8 rootfs tree and build tar/ext4 artifacts.
# Requires: root in Linux/WSL, e2fsprogs (mke2fs -d), gzip, tar.
# Prebuilt runtime/GMenu2X come from X8_DEPLOY_DIR (see README.md).
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
REPO_ROOT=$(cd "$HERE/.." && pwd)
OUT_DIR=${X8_OUT_DIR:-$REPO_ROOT/out/rootfs}
WORK=${X8_WORK_DIR:-/tmp/x8-rootfs-build}
STAGE="$WORK/stage"
DEPLOY=${X8_DEPLOY_DIR:-$REPO_ROOT/out/deploy}
BUSYBOX=${X8_BUSYBOX:-$DEPLOY/bin/busybox}
GMENU2X_SRC=${X8_GMENU2X_SRC:-$REPO_ROOT/GMenu2X_X8}
SIZE_MB=${X8_ROOTFS_SIZE_MB:-320}

[ -f "$BUSYBOX" ] || {
    echo "missing busybox: $BUSYBOX (run rootfs-x8/build-busybox.sh + build-runtime.sh, or set X8_BUSYBOX)" >&2
    exit 1
}
[ -f "$DEPLOY/mnt/gmenu2x/gmenu2x" ] || {
    echo "missing GMenu2X binary in $DEPLOY (run rootfs-x8/build-runtime.sh or set X8_DEPLOY_DIR)" >&2
    exit 1
}
[ -d "$DEPLOY/lib" ] && [ -d "$DEPLOY/usr/lib" ] || { echo "missing runtime libs in $DEPLOY" >&2; exit 1; }

mkdir -p "$OUT_DIR" "$WORK"
rm -rf "$STAGE"
mkdir -p "$STAGE"/{bin,sbin,etc/init.d,dev,proc,sys,tmp,root,run,mnt/gmenu2x,usr/lib,usr/share/gmenu2x,usr/share/fonts/truetype/dejavu,boot,roms,var/log}
chmod 1777 "$STAGE/tmp"
chmod 700 "$STAGE/root"

# --- BusyBox + applets ---
cp "$BUSYBOX" "$STAGE/bin/busybox"
chmod 755 "$STAGE/bin/busybox"
for a in ash awk basename cat chmod chroot clear cp cut date dd depmod devmem \
         dirname dmesg echo env expr false find free getty grep gzip halt head hexdump \
         hostname id insmod kill ln ls mdev mkdir mknod modprobe more mount mountpoint \
         mv pidof poweroff printf ps readlink reboot realpath rm sed sh sleep sort stty \
         switch_root sync tail tar test touch tr true umount uname uniq vi watch wc xargs; do
    [ "$a" = "busybox" ] && continue
    ln -sf busybox "$STAGE/bin/$a"
done
# Sanity check: /bin/busybox must remain the real ELF binary, not a self-loop.
if [ -L "$STAGE/bin/busybox" ] || [ ! -s "$STAGE/bin/busybox" ]; then
    echo "ERROR: /bin/busybox is not a regular file" >&2
    exit 1
fi
ln -sf /bin/busybox "$STAGE/sbin/init"

# --- Repository rootfs overlay (init/main/power scripts) ---
# Copy files explicitly: the repo may live on a Windows mount where directories
# report mode 0777, which must not leak into /etc or /sbin in the image.
mkdir -p "$STAGE/etc/init.d" "$STAGE/sbin" "$STAGE/mnt"
cp "$HERE/rootfs/etc/inittab" "$HERE/rootfs/etc/main" "$STAGE/etc/"
cp "$HERE/rootfs/etc/init.d/rcS" "$STAGE/etc/init.d/rcS"
cp "$HERE/rootfs/sbin/poweroff" "$HERE/rootfs/sbin/reboot" "$STAGE/sbin/"
cp "$HERE/rootfs/mnt/.volume.conf" "$STAGE/mnt/.volume.conf"
chmod 755 "$STAGE/etc" "$STAGE/etc/init.d" "$STAGE/sbin" \
          "$STAGE/etc/main" "$STAGE/etc/init.d/rcS" "$STAGE/sbin/poweroff" "$STAGE/sbin/reboot"
chmod 644 "$STAGE/etc/inittab" "$STAGE/mnt/.volume.conf"

# --- Runtime libraries, GMenu2X binary, data and fonts ---
cp -a "$DEPLOY/lib/." "$STAGE/lib/"
cp -a "$DEPLOY/usr/lib/." "$STAGE/usr/lib/"
cp -a "$DEPLOY/usr/share/fonts/." "$STAGE/usr/share/fonts/"
cp -a "$DEPLOY/usr/share/gmenu2x/." "$STAGE/usr/share/gmenu2x/"
cp -a "$DEPLOY/mnt/gmenu2x/gmenu2x" "$STAGE/mnt/gmenu2x/gmenu2x"
chmod 755 "$STAGE/mnt/gmenu2x/gmenu2x" "$STAGE/lib/ld-linux.so.3" "$STAGE/lib/libc.so.6"
chmod 644 "$STAGE/lib"/lib*.so.* "$STAGE/usr/lib"/lib*.so.*
# Normalize data/font modes (Windows-mounted deploy dir can have 0777 files).
find "$STAGE/usr/share" "$STAGE/usr/lib" "$STAGE/lib" "$STAGE/mnt" -type d -exec chmod 755 {} +
find "$STAGE/usr/share" -type f -exec chmod 644 {} +

# Keep the checked-out GMenu2X_X8 config/input/translation authoritative.
if [ -d "$GMENU2X_SRC/data" ]; then
    cp "$GMENU2X_SRC/data/platform/x8/gmenu2x.conf" "$STAGE/usr/share/gmenu2x/gmenu2x.conf"
    cp "$GMENU2X_SRC/data/platform/x8/input.conf" "$STAGE/usr/share/gmenu2x/input.conf"
    cp "$GMENU2X_SRC/data/translations/Russian" "$STAGE/usr/share/gmenu2x/translations/Russian"
    chmod 644 "$STAGE/usr/share/gmenu2x/gmenu2x.conf" "$STAGE/usr/share/gmenu2x/input.conf" \
              "$STAGE/usr/share/gmenu2x/translations/Russian"
fi

# --- Manifest ---
{
    echo "# X8 rootfs manifest ($(date -u +%Y-%m-%dT%H:%M:%SZ))"
    echo "# busybox:   $(sha256sum "$BUSYBOX" | cut -d' ' -f1)"
    echo "# gmenu2x:   $(sha256sum "$STAGE/mnt/gmenu2x/gmenu2x" | cut -d' ' -f1)"
    echo "# files:"
    ( cd "$STAGE" && find . -type f -printf '%m %p\n' | sort | while read -r mode path; do
        printf '%s %s %s\n' "$mode" "$(sha256sum "$path" | cut -d' ' -f1)" "$path"
    done )
    echo "# symlinks:"
    ( cd "$STAGE" && find . -type l -printf '%p -> %l\n' | sort )
    echo "# directories:"
    ( cd "$STAGE" && find . -type d -printf '%m %p\n' | sort )
} > "$OUT_DIR/x8-rootfs.manifest.txt"

# --- Rootfs tarball for COM10 updates ---
TAR="$OUT_DIR/x8-rootfs.tar.gz"
tar --numeric-owner --owner=0 --group=0 -C "$STAGE" -czf "$TAR" .

# --- Rootfs ext4 image ---
IMG="$OUT_DIR/x8-rootfs.ext4"
rm -f "$IMG"
mke2fs -q -F -t ext4 -L X8ROOTFS -m 0 -d "$STAGE" "$IMG" "${SIZE_MB}M"
e2fsck -fn "$IMG" > "$OUT_DIR/e2fsck.txt"
gzip -9 -n -c "$IMG" > "$OUT_DIR/x8-rootfs.ext4.gz"

( cd "$OUT_DIR" && sha256sum x8-rootfs.tar.gz x8-rootfs.ext4 x8-rootfs.ext4.gz x8-rootfs.manifest.txt > SHA256SUMS )
echo "ROOTFS_BUILD_OK"
echo "stage:  $STAGE"
echo "output: $OUT_DIR"
ls -lh "$OUT_DIR"
cat "$OUT_DIR/SHA256SUMS"
