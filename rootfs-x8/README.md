# X8 board rootfs overlay

This directory is part of the working X8 repository (`Hedzin/MiyooCFW`, branch
`x8-port`). The current image is the **MiyooCFW 2.0 musl rootfs** built by
`build-miyoo-x8.sh` (see below); the overlay files in `rootfs/` and the
`build-all.sh` pipeline are the earlier minimal glibc rootfs and are kept for
reference/fallback.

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

Full Buildroot rootfs integration is not wired up yet; the standalone
WSL/Linux scripts in this directory build the X8 images from repository
sources (see below). The overlay files match the earlier glibc X8 rootfs on
kernel 6.12 #30 (audio).

## MiyooCFW 2.0 rootfs image (musl)

`build-miyoo-x8.sh` is the canonical builder for the current MiyooCFW-rootfs
SD image: p1 FAT32 BOOT (64 MiB), p2 ext4 rootfs (381 MiB), p3 swap (256 MiB),
p4 ext4 MAIN (771 MiB). It uses the extracted MiyooCFW 2.0 musl rootfs/MAIN
trees, the musl-built `GMenu2X_X8` binary, `kernel_x8` and `uboot_x8`; paths
and partition layout are defined at the top of the script (in the reference
WSL environment: `/root/miyoo-rootfs-musl`, `/root/miyoo-data-musl`,
`/root/gmenu2x-musl-stripped`, `/root/kernel_x8`, `/root/x8-clone-test/out/uboot`).
X8 glue is written into `/etc/inittab`, `/etc/init.d/rcS` and `/etc/main`:
USB CDC-ACM console, panel/backlight/colmod/gamma restore, and a MiyooCFW-style
launcher that runs `/mnt/gmenu2x/gmenu2x`; `DejaVuSansCondensed.ttf` is copied
from `/usr/share/commander` to `/usr/share/fonts/truetype/dejavu/`. Output:
`x8-miyoo.img`, `x8-miyoo.img.gz`, `p1.fat`, `p2-rootfs.ext4`,
`p4-data.ext4`, `SHA256SUMS`, `sfdisk-layout.txt`, `e2fsck-*.txt`.

Reference build of the current image: kernel #14 (`miyoo-battery`),
`artifacts/images/x8-miyoocfw-20261217/x8-miyoo.img` (sha256
`160e09baab83b96aaef468cd7fc68dd969466a082b25812a7512271670c66e27`).

The `buildroot_x8/` submodule is a Buildroot fork with
`configs/x8_musl_sdk_defconfig` synchronized to the prebuilt
`arm-buildroot-linux-musleabi` SDK (GCC 10.3.0, musl 1.2.2, static libs);
run `make x8_musl_sdk_defconfig && make sdk` inside `buildroot_x8/` to rebuild
the matching SDK.

## Building the firmware from source (WSL/Linux)

All X8 components are built from repository content and pinned upstream
tarballs into `out/` (ignored by git; no research-tree paths are required).
This `build-all.sh` pipeline is the earlier minimal glibc rootfs build
(current MiyooCFW musl image — see `build-miyoo-x8.sh` above):

- `uboot_x8/` — `Hedzin/uboot_x8`, branch `x8`, gitlink `d1960099`:
  mainline U-Boot v2023.01 + X8 UART2/SDC1/LCD/video-console support;
- `kernel_x8/` — `Hedzin/kernel_x8`, branch `x8`, gitlink `ad54a5a31`:
  mainline Linux 6.12 + X8 display/input/power/audio support;
- `GMenu2X_X8/` — `Hedzin/GMenu2X_X8`, branch `x8-port`, gitlink `8459002`:
  X8 frontend;
- `rootfs-x8/` — overlay, boot configs (`boot/extlinux.conf`,
  `boot/options.cfg`), BusyBox 1.36.1 config (`configs/busybox.config`) and
  build scripts.

The upstream `uboot` (`MiyooCFW/uboot` 2020.07) and `kernel`
(`MiyooCFW/kernel` 5.15) submodules are kept unmodified for reference and are
not used by the X8 build.

Build in Linux/WSL (case-sensitive filesystem required for the kernel; do not
initialize `kernel_x8` on case-insensitive NTFS). Required tools:
`build-essential gcc-arm-linux-gnueabi g++-arm-linux-gnueabi bison flex
libssl-dev bc python3-dev python3-setuptools swig device-tree-compiler
autoconf automake libtool pkg-config e2fsprogs dosfstools mtools gzip tar curl
fonts-dejavu-core`; run as root for `mke2fs -d`.

```sh
git submodule update --init uboot_x8 kernel_x8 GMenu2X_X8
bash rootfs-x8/build-all.sh
```

`build-all.sh` runs the individual scripts (each writes its logs to stdout and
supports `X8_SKIP_UBOOT=1`, `X8_SKIP_KERNEL=1`, `X8_SKIP_BUSYBOX=1`,
`X8_SKIP_RUNTIME=1`, `X8_SKIP_ROOTFS=1`, `X8_SKIP_SD=1`):

- `build-uboot.sh` — builds `uboot_x8` (`x8_sd_defconfig` by default; use
  `X8_UBOOT_DEFCONFIG=x8_defconfig` for the FEL/bring-up variant) into
  `out/uboot/` (`u-boot-sunxi-with-spl.bin`, `u-boot.bin`, `u-boot-spl.bin`,
  `u-boot.config`, `SHA256SUMS`). The SD config uses the default
  `bootcmd=run distro_bootcmd` and `extlinux`; the FEL config has a
  fixed-address `bootz` command.
- `build-kernel.sh` — builds the current `kernel_x8` (`x8_defconfig`) into
  `out/kernel/` (`zImage`, `suniv-f1c100s-x8.dtb`, `kernel.config`,
  `SHA256SUMS`). For the current `ad54a5a31` kernel the DTB sha256 is
  `05bc44a38a8a987a01f16dbacb541b5e79229e7417a98d419fe52972e0f7f741`
  (kernel #14); the older `audio-r30` DTB `3b5446f7…` was for
  `0523d7bd5`.
- `build-busybox.sh` — builds static ARM BusyBox 1.36.1 from the pinned
  tarball using `configs/busybox.config` into `out/busybox/`.
- `build-runtime.sh` — builds zlib 1.3.1, libpng 1.6.43, freetype 2.13.2,
  SDL 1.2.15 (with `GMenu2X_X8/patches/sdl-1.2.15-x8-nokeyboard.patch` and OSS
  audio), SDL_ttf 2.0.11 and `GMenu2X_X8`, and assembles `out/deploy/`
  (`bin/busybox`, `lib/` glibc/libstdc++, `usr/lib/` SDL/freetype/png/zlib,
  `usr/share/gmenu2x`, `usr/share/fonts/truetype/dejavu/DejaVuSans.ttf`,
  `mnt/gmenu2x/gmenu2x`). Sources are downloaded into `X8_SOURCE_CACHE`
  (default `$HOME/.cache/x8-sources`) with pinned SHA-256 checksums.
- `build-rootfs.sh` — assembles the clean staging tree from the overlay,
  BusyBox, runtime deploy data and `GMenu2X_X8` config/input/Russian
  translation, then writes `out/rootfs/` (`x8-rootfs.tar.gz`,
  `x8-rootfs.ext4`, `.gz`, manifest, `SHA256SUMS`). 320 MiB ext4 labelled
  `X8ROOTFS`.
- `build-sd-image.sh` — builds the 1345 MiB SD image in `out/sd/` (`x8-sd.img`,
  `x8-sd.img.gz`, `x8-boot.fat`, `sfdisk-layout.txt`, `e2fsck.txt`,
  `SHA256SUMS`) with:
  - U-Boot SD payload at byte offset 8192;
  - p1 `X8BOOT` FAT32 (1 MiB..1025 MiB): `zImage`, `suniv-f1c100s-x8.dtb`,
    `extlinux/extlinux.conf` (`root=/dev/mmcblk1p2 rootwait rw`) and
    `options.cfg`;
  - p2 ext4 `X8ROOTFS` (1025 MiB..1345 MiB): the rootfs image.

Inputs can be overridden for local experiments: `X8_UBOOT_SRC`,
`X8_KERNEL_SRC`, `X8_GMENU2X_SRC`, `X8_DEPLOY_DIR`, `X8_BUSYBOX`,
`X8_ROOTFS_IMG`, `X8_UBOOT`, `X8_BOOT_DIR`, `X8_EXTLINUX`, `X8_OPTIONS_CFG`,
`X8_OUT_DIR`, `X8_SD_OUT_DIR`, `X8_SOURCE_CACHE`, `X8_*_WORK_DIR`,
`X8_ROOTFS_SIZE_MB`, `X8_CROSS_COMPILE`, `X8_JOBS`. With default settings
every input comes from the repository submodules or `out/`.

### Verified reference artifacts

The former research artifacts are no longer required as build inputs, but
remain useful as references for comparison:

- verified SD U-Boot payload `artifacts/uboot-sd-80c00000/u-boot-sunxi-with-spl-x8-sd.bin`
  (407,996 bytes, sha256 `b233d90a…`). Building the same X8 source at the
  `v2023.01` base with dirty X8 changes reproduces the same size and differs
  only in embedded build date/time digits + eGON checksum; a clean `x8` branch
  commit appends `-00001-g<hash>` to the version banner (+20 bytes). The
  repository `boot/extlinux.conf` matches the verified SD config byte-for-byte.
- verified kernel/DTB `artifacts/boot-linux/audio-r30` (kernel 6.12 #30);
  `build-kernel.sh` produces the identical DTB (sha256 `3b5446f7…`).
- verified rootfs manifest `artifacts/images/x8-rootfs-20261216/x8-rootfs.manifest.txt`
  — a fresh pipeline build has the identical file/symlink layout; binaries
  rebuilt from source have different build IDs/debug paths, so their hashes
  differ from the historical artifacts.
- verified SD layout: first 8 KiB untouched, U-Boot at offset 8192, FAT32 p1
  at sector 2048, ext4 p2 at sector 2099200. Do not write the image to a card
  smaller than 1.41 GB.

Write `out/sd/x8-sd.img` with any raw-image writer (Win32DiskImager/Rufus on
Windows, or `dd if=out/sd/x8-sd.img of=/dev/sdX bs=4M conv=fsync` on Linux).
