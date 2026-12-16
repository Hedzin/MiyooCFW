# X8 board rootfs overlay

Minimal rootfs startup files for the X8 port, adapted from MiyooCFW
`board/miyoo/rootfs` with the same `HOME=/mnt`, `BOOTDIR=/boot`, `ROMS=/roms`,
`/mnt/autoexec.sh`, `/tmp/frontend.active`, `/mnt/.backlight.conf` and
`/mnt/.volume.conf` conventions.

- `etc/inittab` starts GMenu2X on `tty1` via `/etc/main` with respawn and keeps
  the USB CDC-ACM debug shell on `ttyGS0`.
- `etc/init.d/rcS` mounts proc/sys/devtmpfs, volatile `/tmp` (tmpfs, 2 MiB),
  read-only FAT boot partition at `/boot`, and configures the USB CDC-ACM
  gadget before init starts the frontend.
- `etc/main` restores backlight brightness, runs optional `/mnt/autoexec.sh`,
  detaches fbcon from `/dev/fb0`, starts `/mnt/gmenu2x/gmenu2x`, and uses
  `/boot/options.cfg` (`DEBUG=1`, `DEBUG_GMENU2X=1`) for logging.
- `mnt/.volume.conf` is the MiyooCFW-compatible saved volume level (0..9,
  default `7`). GMenu2X restores it at startup and keeps it in sync from
  `Settings > Audio volume` and the X8 VOL+/VOL− keys, driving the mainline
  F1C100s codec headphone volume through the kernel OSS mixer (`/dev/mixer`,
  `ALTPCM`; kernel 6.12 #30 with ALSA + `SND_MIXER_OSS`/`SND_PCM_OSS`).
  SDL 1.2.15 is built with OSS audio (`/dev/dsp`) so SDL applications and
  emulators output sound as well.
- `sbin/poweroff` and `sbin/reboot` implement sync → remount `/` read-only →
  `busybox poweroff/reboot -f` for the X8 power MCU latch.

Buildroot integration for the full X8 image is still to be wired up; these
files match the deployed X8 rootfs on kernel 6.12 #30 (audio).

## Kernel source (`kernel_x8` submodule)

The X8 kernel (mainline Linux 6.12 + X8 display/input/power/audio support)
lives in the `kernel_x8` submodule: `Hedzin/kernel_x8`, branch `x8`
(gitlink `0523d7bd5`). It includes `arch/arm/configs/x8_defconfig` and
`arch/arm/boot/dts/allwinner/suniv-f1c100s-x8.dts`; see its `README.md`.
The legacy upstream `kernel` submodule (`MiyooCFW/kernel` 5.15) is kept
unmodified for reference and is not used by the X8 build.

Build in Linux/WSL (a case-sensitive filesystem is required; Windows cannot
hold kernel files that differ only by case, such as `xt_MARK.h`/`xt_mark.h`):

```sh
git submodule update --init kernel_x8
cd kernel_x8
make ARCH=arm CROSS_COMPILE=arm-linux-gnueabi- x8_defconfig
make ARCH=arm CROSS_COMPILE=arm-linux-gnueabi- -j$(nproc) zImage dtbs
```

Outputs: `arch/arm/boot/zImage` and
`arch/arm/boot/dts/allwinner/suniv-f1c100s-x8.dtb`. The built DTB is identical
to the verified `artifacts/boot-linux/audio-r30/suniv-f1c100s-x8.dtb`
(sha256 `3b5446f7…`); `zImage` changes only by build number/timestamp.
On Windows leave `kernel_x8` uninitialized and use the WSL checkout.

## U-Boot source (`uboot_x8` submodule)

The X8 bootloader (mainline U-Boot v2023.01 + X8 UART2/SDC1/LCD/video-console
support) lives in the `uboot_x8` submodule: `Hedzin/uboot_x8`, branch `x8`
(gitlink `d1960099`). See its `README.md` for details. The legacy upstream
`uboot` submodule (`MiyooCFW/uboot` 2020.07) is kept unmodified for reference
and is not used by the X8 build.

Build in Linux/WSL:

```sh
git submodule update --init uboot_x8
cd uboot_x8
# SD production config (distro_bootcmd + extlinux, matches the verified SD payload)
make ARCH=arm CROSS_COMPILE=arm-linux-gnueabi- x8_sd_defconfig
make ARCH=arm CROSS_COMPILE=arm-linux-gnueabi- -j$(nproc)
```

Use `x8_defconfig` instead of `x8_sd_defconfig` for the FEL/bring-up variant
with the fixed-address `bootz` command. Outputs: `u-boot-sunxi-with-spl.bin`
(write at offset 8192), `spl/u-boot-spl.bin`, `u-boot.bin`.

The verified SD payload is
`artifacts/uboot-sd-80c00000/u-boot-sunxi-with-spl-x8-sd.bin` (407,996 bytes,
sha256 `b233d90a…`). Building the same X8 source at the `v2023.01` base with
dirty X8 changes produces the same size and differs only in the embedded
build date/time digits/eGON checksum; a clean `x8` branch commit appends
`-00001-g<hash>` to the version banner (image is 20 bytes larger). The FEL
variant builds to 408,124 bytes (dirty base) / 408,144 bytes (clean commit).
`build-sd-image.sh` defaults to the verified artifact; pass `X8_UBOOT=...` to
use a locally built image instead.

## Building rootfs and SD image (WSL/Linux)

`build-rootfs.sh` assembles a clean staging tree from the repository overlay,
the static BusyBox, the prebuilt runtime libraries and the current GMenu2X_X8
binary/data, then writes:

- `x8-rootfs.tar.gz` — staging tree for updates over COM10;
- `x8-rootfs.ext4` and `.gz` — 320 MiB ext4 image labelled `X8ROOTFS`;
- `x8-rootfs.manifest.txt` — modes, SHA-256 hashes, symlinks and directories.

Inputs can be overridden with `X8_DEPLOY_DIR`, `X8_BUSYBOX`,
`X8_GMENU2X_SRC`, `X8_OUT_DIR`, `X8_ROOTFS_SIZE_MB`.
The staging data (`lib/`, `usr/lib/`, `usr/share/gmenu2x`, font and
`mnt/gmenu2x/gmenu2x`) comes from `X8_DEPLOY_DIR` (default `/root/x8-deploy`),
the BusyBox binary from `/root/busybox-1.36.1/busybox`; GMenu2X config,
`input.conf` and Russian translation are taken from the checked-out
`GMenu2X_X8` submodule.

`build-sd-image.sh` creates a complete 1345 MiB SD image with the proven X8
layout:

- U-Boot SD payload (`u-boot-sunxi-with-spl-x8-sd.bin`) at byte offset 8192;
- p1 `X8BOOT` FAT32 (1 MiB..1025 MiB): `zImage`, `suniv-f1c100s-x8.dtb`,
  `extlinux/extlinux.conf` (direct `root=/dev/mmcblk1p2 rootwait rw`);
- p2 ext4 `X8ROOTFS` (1025 MiB..1345 MiB): rootfs from `build-rootfs.sh`.

Outputs: raw `x8-sd.img`, compressed `x8-sd.img.gz`, `x8-boot.fat`,
`sfdisk-layout.txt`, `SHA256SUMS`. Input paths can be overridden with
`X8_ROOTFS_IMG`, `X8_UBOOT`, `X8_BOOT_DIR`, `X8_EXTLINUX`, `X8_SD_OUT_DIR`.
The defaults use the verified audio-enabled kernel/DTB (#30,
`artifacts/boot-linux/audio-r30`) and the matching rootfs image built by
`build-rootfs.sh` (audio-enabled SDL 1.2.15 + GMenu2X_X8 with volume control).

Run in WSL (requires root for `mke2fs -d`; `dosfstools` and `mtools` installed):

```sh
bash rootfs-x8/build-rootfs.sh
bash rootfs-x8/build-sd-image.sh
```

The resulting image uses the currently verified audio kernel/DTB
(`artifacts/boot-linux/audio-r30`, kernel 6.12 #30) and can be written to an SD
card with any raw-image writer (Win32DiskImager/Rufus on Windows, or
`dd if=x8-sd.img of=/dev/sdX bs=4M conv=fsync` on Linux).  The first 1.41 GB
match the existing working card layout; do not write to a smaller card.
