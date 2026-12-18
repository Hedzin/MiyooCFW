#!/bin/bash
# Build X8 SD image using the real MiyooCFW musl rootfs and MAIN data partition,
# with our X8 U-Boot, kernel 6.12 and X8-adapted init/launcher.
set -euo pipefail

MIYOO_ROOT=/root/miyoo-rootfs-musl
MIYOO_DATA=/root/miyoo-data-musl
GM2X_MUSL=/root/gmenu2x-x8-dist/gmenu2x
KERNEL_DIR=/root/kernel_x8
UBOOT=/root/x8-clone-test/out/uboot/u-boot-sunxi-with-spl.bin
WORK=/root/miyoo-x8-build-v23
ROOTFS=$WORK/rootfs
DATA=$WORK/data
BOOT=$WORK/boot

# Partition layout (512-byte sectors): p1 FAT32 BOOT 64 MiB, p2 rootfs ext4
# 381 MiB, p3 swap 256 MiB, p4 data ext4 ~770 MiB.
P1_START=2048
P1_SECTORS=131072
P2_START=133120
P2_SECTORS=780288
P3_START=913408
P3_SECTORS=524288
P4_START=1437696
P4_SECTORS=1577472
TOTAL_SECTORS=$((P4_START + P4_SECTORS))

for f in "$MIYOO_ROOT/etc/main" "$MIYOO_DATA/gmenu2x/gmenu2x" "$GM2X_MUSL" \
         "$KERNEL_DIR/arch/arm/boot/zImage" \
         "$KERNEL_DIR/arch/arm/boot/dts/allwinner/suniv-f1c100s-x8.dtb" "$UBOOT"; do
    [ -e "$f" ] || { echo "missing input: $f" >&2; exit 1; }
done

rm -rf "$WORK"
mkdir -p "$WORK" "$BOOT/extlinux"
cp -a "$MIYOO_ROOT" "$ROOTFS"
cp -a "$MIYOO_DATA" "$DATA"

# User-card mount point (persists on MAIN even when the user card is absent).
mkdir -p "$DATA/user"
chmod 755 "$DATA/user"

# RetroArch defaults for X8: SDL 1.2 rs90 output (no OpenGL), ALSA, SDL input.
mkdir -p "$DATA/.retroarch"
cat > "$DATA/.retroarch/retroarch.cfg" <<'EOR'
video_driver = "sdl_rs90"
audio_driver = "alsa"
input_driver = "sdl"
input_joypad_driver = "sdl"
EOR

# --- X8 hardware glue in rootfs ------------------------------------------------
cat > "$ROOTFS/etc/inittab" <<'EOF'
# /etc/inittab for X8 running MiyooCFW rootfs
::sysinit:/bin/mount -t proc proc /proc
::sysinit:/bin/mkdir -p /dev/pts
::sysinit:/bin/mkdir -p /dev/shm
::sysinit:/bin/mount -a
::sysinit:/bin/hostname -F /etc/hostname
::sysinit:/bin/mount /dev/mmcblk1p4 /mnt -o noatime,nodiratime,exec
::sysinit:/bin/mount /dev/mmcblk1p1 /boot -t vfat -o ro,exec,sync,utf8
::sysinit:/sbin/swapon /dev/mmcblk1p3
::sysinit:/etc/init.d/rcS
tty1::respawn:/etc/main
ttyGS0::respawn:/bin/sh
::shutdown:/sbin/swapoff -a
::shutdown:/bin/umount -a -r
EOF

cat > "$ROOTFS/etc/init.d/rcS" <<'EOF'
#!/bin/sh
export PATH=/bin:/sbin:/usr/bin:/usr/sbin

mkdir -p /proc /sys /dev /tmp /mnt /boot /dev/pts /dev/shm /run
mount -t proc proc /proc 2>/dev/null
mount -t sysfs sysfs /sys 2>/dev/null
if ! mountpoint -q /dev; then
    mount -t devtmpfs devtmpfs /dev 2>/dev/null
fi
if ! mountpoint -q /tmp; then
    mount -t tmpfs -o size=16m,mode=1777 tmpfs /tmp 2>/dev/null
fi
if ! mountpoint -q /run; then
    mount -t tmpfs -o size=4m,mode=755 tmpfs /run 2>/dev/null
fi

# USB CDC-ACM gadget console (COM10) for debugging/management.
mkdir -p /sys/kernel/config
mount -t configfs configfs /sys/kernel/config 2>/dev/null
g=/sys/kernel/config/usb_gadget/g1
if [ ! -d "$g" ]; then
    mkdir -p "$g" "$g/strings/0x409" "$g/functions/acm.GS0" "$g/configs/c.1"
    echo 0x1d6b > "$g/idVendor"
    echo 0x0104 > "$g/idProduct"
    echo X8 > "$g/strings/0x409/manufacturer"
    echo 'X8 CDC ACM' > "$g/strings/0x409/product"
    echo 123456 > "$g/strings/0x409/serialnumber"
    ln -s "$g/functions/acm.GS0" "$g/configs/c.1/acm.GS0"
fi
i=0
udc=''
while [ "$i" -lt 20 ]; do
    udc=$(ls /sys/class/udc/ 2>/dev/null | head -1)
    [ -n "$udc" ] && break
    i=$((i + 1))
    sleep 1
done
if [ -n "$udc" ]; then
    echo "$udc" > "$g/UDC" 2>/dev/null || true
fi

# User SD card (SDC0, 1-bit on PF1-PF3) is mounted under /mnt/user.
if [ -b /dev/mmcblk0p1 ]; then
    mkdir -p /mnt/user
    mount -t vfat -o utf8,shortname=mixed,noatime,nodiratime /dev/mmcblk0p1 /mnt/user 2>/dev/null || true
fi
# Expose user-card ROMs in the standard /mnt/roms selector directories.
if mountpoint -q /mnt/user && [ -d /mnt/user/roms ]; then
    for d in NES GB GBC GBA SMD SNES; do
        [ -d "/mnt/user/roms/$d" ] || continue
        if [ -d "/mnt/roms/$d" ]; then
            for f in "/mnt/user/roms/$d"/*; do
                [ -f "$f" ] || continue
                ln -sf "$f" "/mnt/roms/$d/${f##*/}"
            done
        else
            ln -sfn "/mnt/user/roms/$d" "/mnt/roms/$d"
        fi
    done
fi

# Restore X8 panel/brightness settings early (same files as MiyooCFW/GMenu2X).
if [ -r /mnt/.backlight.conf ] && [ -w /sys/class/backlight/backlight/brightness ]; then
    lid=$(/bin/cat /mnt/.backlight.conf 2>/dev/null)
    case "$lid" in ''|*[!0-9]*) lid=7 ;; esac
    [ "$lid" -lt 1 ] && lid=1
    [ "$lid" -gt 10 ] && lid=10
    echo "$lid" > /sys/class/backlight/backlight/brightness
fi
if [ -r /mnt/.colmod.conf ] && [ -w /sys/devices/platform/panel/colmod ]; then
    val=$(/bin/cat /mnt/.colmod.conf 2>/dev/null)
    case "$val" in 0x55|0x66|55|66) echo "$val" > /sys/devices/platform/panel/colmod ;; esac
fi
if [ -r /mnt/.gamma.conf ] && [ -w /sys/devices/platform/panel/gamma ]; then
    val=$(/bin/cat /mnt/.gamma.conf 2>/dev/null)
    case "$val" in x8|nds) echo "$val" > /sys/devices/platform/panel/gamma ;; esac
fi
EOF
chmod 755 "$ROOTFS/etc/init.d/rcS"
chmod 644 "$ROOTFS/etc/inittab"

cat > "$ROOTFS/etc/main" <<'EOF'
#!/bin/busybox sh
# X8 frontend launcher based on MiyooCFW /etc/main.
# Keeps MiyooCFW HOME/BOOTDIR/autoexec.sh conventions, but uses X8 kernel
# interfaces (DRM fbdev, evdev, x8 backlight/power) instead of Miyoo modules.
export HOME=/mnt
export ROOT=/mnt
export SDL_NOMOUSE=1
START="${HOME}/autoexec.sh"
BOOTDIR=/boot
LOGS=/dev/null

# Optional user hook, same convention as MiyooCFW autoexec.sh.
if [ -x "$START" ] && [ ! -e /tmp/frontend.active ]; then
    . "$START" >> "$LOGS" 2>&1
fi

# Detach fbcon from /dev/fb0 so late kernel/console messages cannot draw over
# the directly rendered GMenu2X surface.
for v in /sys/class/vtconsole/vtcon*; do
    if [ -w "$v/bind" ]; then
        echo 0 > "$v/bind" 2>/dev/null
    fi
done

while :; do
    if [ -x "$HOME/gmenu2x/gmenu2x" ]; then
        cd "$HOME/gmenu2x" || exit 1
        ./gmenu2x >>/tmp/gmenu2x.log 2>&1
    fi
    sleep 1
done
EOF
chmod 755 "$ROOTFS/etc/main"

# --- X8 GMenu2X (MiyooCFW upstream + minimal X8 patch, musl) -----------------
cp "$GM2X_MUSL" "$DATA/gmenu2x/gmenu2x"
chmod 755 "$DATA/gmenu2x/gmenu2x"
chown 0:0 "$DATA/gmenu2x/gmenu2x"
# The 320x240 MiyooCFW skins in $DATA/gmenu2x/skins are used untouched.

# --- Boot partition: our U-Boot/extlinux + kernel 6.12 ------------------------
cp "$KERNEL_DIR/arch/arm/boot/zImage" "$BOOT/zImage"
cp "$KERNEL_DIR/arch/arm/boot/dts/allwinner/suniv-f1c100s-x8.dtb" "$BOOT/suniv-f1c100s-x8.dtb"
cat > "$BOOT/extlinux/extlinux.conf" <<'EOF'
DEFAULT x8
LABEL x8
  LINUX /zImage
  FDT /suniv-f1c100s-x8.dtb
  APPEND earlycon=uart8250,mmio32,0x01c25800 keep_bootcon clk_ignore_unused ignore_loglevel deferred_probe_timeout=30 root=/dev/mmcblk1p2 rootwait rw
EOF
cat > "$BOOT/options.cfg" <<'EOF'
DEBUG=0
DEBUG_GMENU2X=0
EOF

# --- Build filesystem images ---------------------------------------------------
P1="$WORK/p1.fat"
truncate -s $((P1_SECTORS * 512)) "$P1"
mkfs.vfat -F 32 -n BOOT "$P1" >/dev/null
mmd -i "$P1" ::/extlinux
mcopy -i "$P1" "$BOOT/zImage" ::/zImage
mcopy -i "$P1" "$BOOT/suniv-f1c100s-x8.dtb" ::/suniv-f1c100s-x8.dtb
mcopy -i "$P1" "$BOOT/extlinux/extlinux.conf" ::/extlinux/extlinux.conf
mcopy -i "$P1" "$BOOT/options.cfg" ::/options.cfg

P2="$WORK/p2-rootfs.ext4"
truncate -s $((P2_SECTORS * 512)) "$P2"
mke2fs -q -F -t ext4 -L rootfs -m 0 -d "$ROOTFS" "$P2"
e2fsck -fn "$P2" > "$WORK/e2fsck-rootfs.txt"

P3="$WORK/p3-swap.img"
dd if=/dev/zero of="$P3" bs=1M count=256 status=none
chmod 600 "$P3"
mkswap -L swap "$P3" >/dev/null

P4="$WORK/p4-data.ext4"
truncate -s $((P4_SECTORS * 512)) "$P4"
mke2fs -q -F -t ext4 -L MAIN -m 0 -d "$DATA" "$P4"
e2fsck -fn "$P4" > "$WORK/e2fsck-data.txt"

IMG="$WORK/x8-miyoo.img"
truncate -s $((TOTAL_SECTORS * 512)) "$IMG"
cat > "$WORK/sfdisk.in" <<EOF
label: dos
unit: sectors
start=$P1_START, size=$P1_SECTORS, type=c, bootable
start=$P2_START, size=$P2_SECTORS, type=83
start=$P3_START, size=$P3_SECTORS, type=82
start=$P4_START, size=$P4_SECTORS, type=83
EOF
sfdisk --quiet --no-reread "$IMG" < "$WORK/sfdisk.in"

dd if="$UBOOT" of="$IMG" bs=512 seek=16 conv=notrunc,sparse status=none
dd if="$P1" of="$IMG" bs=512 seek="$P1_START" conv=notrunc,sparse status=none
dd if="$P2" of="$IMG" bs=512 seek="$P2_START" conv=notrunc,sparse status=none
dd if="$P3" of="$IMG" bs=512 seek="$P3_START" conv=notrunc,sparse status=none
dd if="$P4" of="$IMG" bs=512 seek="$P4_START" conv=notrunc,sparse status=none

# Verify embedded regions.
uboot_size=$(stat -c%s "$UBOOT")
[ "$(dd if="$IMG" bs=1 skip=8192 count="$uboot_size" status=none | sha256sum | cut -d' ' -f1)" = "$(sha256sum "$UBOOT" | cut -d' ' -f1)" ]
[ "$(dd if="$IMG" bs=512 skip="$P1_START" count="$P1_SECTORS" status=none | sha256sum | cut -d' ' -f1)" = "$(sha256sum "$P1" | cut -d' ' -f1)" ]
[ "$(dd if="$IMG" bs=512 skip="$P2_START" count="$P2_SECTORS" status=none | sha256sum | cut -d' ' -f1)" = "$(sha256sum "$P2" | cut -d' ' -f1)" ]
[ "$(dd if="$IMG" bs=512 skip="$P3_START" count="$P3_SECTORS" status=none | sha256sum | cut -d' ' -f1)" = "$(sha256sum "$P3" | cut -d' ' -f1)" ]
[ "$(dd if="$IMG" bs=512 skip="$P4_START" count="$P4_SECTORS" status=none | sha256sum | cut -d' ' -f1)" = "$(sha256sum "$P4" | cut -d' ' -f1)" ]

gzip -9 -n -c "$IMG" > "$WORK/x8-miyoo.img.gz"
sfdisk -d "$IMG" | sed "s#$IMG#x8-miyoo.img#" > "$WORK/sfdisk-layout.txt"
( cd "$WORK" && sha256sum x8-miyoo.img x8-miyoo.img.gz p1.fat p2-rootfs.ext4 p4-data.ext4 > SHA256SUMS )
echo "MIYOO_X8_BUILD_OK"
ls -lh "$WORK/x8-miyoo.img" "$WORK/x8-miyoo.img.gz" "$WORK/p1.fat" "$WORK/p2-rootfs.ext4" "$WORK/p4-data.ext4"
cat "$WORK/SHA256SUMS"
