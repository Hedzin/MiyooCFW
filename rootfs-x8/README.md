# X8 board rootfs overlay

This directory is part of the working X8 repository (`Hedzin/MiyooCFW`, branch
`x8-port`). The canonical image is built by Buildroot from
`../buildroot_x8/configs/x8_musl_defconfig` (see
`../buildroot_x8/board/x8/README.md`); `rootfs/` is the X8 rootfs overlay
used by that build. The overlay `/etc/inittab`, `/etc/init.d/rcS` and
`/etc/main` match the MiyooCFW 2.0 musl image (`build-miyoo-x8.sh`), with
`/usr/sbin/x8-firstboot` added to the `sysinit` list for the Buildroot EXT4
MAIN partition. The `build-*.sh` scripts and `build-miyoo-x8.sh` below are
kept for reference/fallback.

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
  detaches fbcon from `/dev/fb0`, starts `/usr/bin/daemon` (MiyooCFW hotkeys,
  volume/backlight, screenshots, battery warning) once, starts
  `/mnt/gmenu2x/gmenu2x`, and uses `/boot/options.cfg` (`DEBUG=1`,
  `DEBUG_GMENU2X=1`, `HOTKEY_CUSTOM=1`) for logging/hotkeys.
- `mnt/.volume.conf` is the MiyooCFW-compatible saved volume level (0..9,
  default `7`). GMenu2X restores it at startup and keeps it in sync from
  `Settings > Audio volume` and X8 VOL+/VOL− keys; both GMenu2X and
  `miyoo-daemon` use `/dev/miyoo_snd` ioctls, which `x8_miyoo_compat` maps to
  the mainline F1C100s codec headphone volume. Raw X8 VOL+/VOL− keys are
  handled directly in `x8-input` (`x8_miyoo_volume_step`). SDL 1.2.15 is built
  with OSS audio (`/dev/dsp`) so SDL applications and emulators output sound.
  `.backlight.conf` (1..10) is applied to
  `/sys/class/backlight/backlight/brightness` by GMenu2X/daemon.
- OSD: GMenu2X contains upstream SDL popup OSD (`setVolume`/`setBacklight`
  with `popup=true`), triggered on Miyoo by SELECT+L1/R1, but on X8 those
  keys share one ADC ladder and the combo is physically impossible; the
  `miyoo-daemon` `MIYOO_FB0_PUT_OSD` ioctl is a no-op in both upstream Miyoo
  kernel and X8 compat. There is no graphical OSD in the current image.
- `sbin/poweroff` and `sbin/reboot` implement sync → remount `/` read-only →
  `busybox poweroff/reboot -f` for the X8 power MCU latch.

The Buildroot rootfs integration lives in `../buildroot_x8`
(`configs/x8_musl_defconfig` + `board/x8/`); the standalone WSL/Linux
scripts below remain as a reference/fallback pipeline.

## MiyooCFW 2.0 rootfs image (musl)

`build-miyoo-x8.sh` is the reference builder for the earlier MiyooCFW-rootfs
SD image: p1 FAT32 BOOT (64 MiB), p2 ext4 rootfs (381 MiB), p3 swap (256 MiB),
p4 ext4 MAIN (771 MiB). It uses the extracted MiyooCFW 2.0 musl rootfs/MAIN
trees, the musl-built upstream MiyooCFW GMenu2X binary (`gmenu2x-x8-dist`),
`kernel_x8` and `uboot_x8`; paths and partition layout are defined at the top
of the script (in the reference WSL environment:
`/root/miyoo-rootfs-musl`, `/root/miyoo-data-musl`,
`/root/gmenu2x-x8-dist/gmenu2x`, `/root/kernel_x8`,
`/root/x8-clone-test/out/uboot/u-boot-sunxi-with-spl.bin`, work dir
`/root/miyoo-x8-build-v23`).

X8 glue written into the image:
- `/etc/inittab`: mount `/dev/mmcblk1p4` on `/mnt`, `/dev/mmcblk1p1` on `/boot`,
  swap on `/dev/mmcblk1p3`, `/etc/init.d/rcS`, `/etc/main` respawn on `tty1`
  and USB CDC-ACM debug shell on `ttyGS0`.
- `/etc/init.d/rcS`: USB CDC-ACM gadget console; mounts the second user SD
  card `/dev/mmcblk0p1` (SDC0, 1-bit PF1-PF3) at `/mnt/user` and mirrors
  `/mnt/user/roms/<SYS>` into `/mnt/roms` via symlinks (existing directories
  get per-file links, missing ones get a directory link); restores
  `/mnt/.backlight.conf`, `/mnt/.colmod.conf`, `/mnt/.gamma.conf`.
- `/etc/main`: no `SDL_NOKEYBOARD`; detaches fbcon and runs upstream GMenu2X
  with logging to `/tmp/gmenu2x.log`.
- `/mnt/.retroarch/retroarch.cfg`: minimal defaults `video_driver="sdl_rs90"`,
  `audio_driver="alsa"`, `input_driver="sdl"`, `input_joypad_driver="sdl"`.
- `/mnt/user`: empty mount point persisted on MAIN when the user card is absent.
- 320x240 MiyooCFW skins in `/mnt/gmenu2x/skins` are used untouched.

Reference build of the current v23 image (kernel v22 with VOL+/-, DTB with
1-bit `mmc0`, patched upstream GMenu2X): `artifacts/images/x8-miyoocfw-20261218-v23/`
(`x8-miyoo.img` sha256
`35884c595c36af17bde1d22c587336f72681f7c1db0ef82349c94e2c6eec0273`). The
v23 image still contains the stock MiyooCFW RetroArch; the rebuilt RetroArch
1.22.2 direct-32bpp binary is currently installed on the live SD card and
kept in `artifacts/retroarch-x8/`.

### Upstream GMenu2X (MiyooCFW) with minimal X8 patch

Current images use the original [`MiyooCFW/gmenu2x`](https://github.com/MiyooCFW/gmenu2x)
`f11610a` (320x240 UI, original MiyooCFW skins and F1C100S platform code)
instead of the legacy 800x480 `GMenu2X_X8` fork. The only X8 edits are in
`patches/gmenu2x-miyoo-x8.patch`:
- `src/platform/miyoo.h`: `bpp = 32` (XRGB8888 for the MACC-rotated 320x240
  fb0) and swap device `/dev/mmcblk1p3`;
- `src/gmenu2x.cpp`: remove `setenv("SDL_FBCON_DONT_CLEAR", "1", 0)` — SDL
  1.2 fbcon has no double-buffer `flip_address[]` on X8 and `FB_VideoQuit`
  would `memcpy(NULL, NULL)` on exit.

Build with the X8 musl SDK and MiyooCFW rootfs libraries (SDL, SDL_ttf, SDL_image, PNG, freetype):

```sh
X8_GMENU2X_SRC=/root/gmenu2x-miyoo-x8 \
X8_GMENU2X_DIST=/root/gmenu2x-x8-dist \
X8_GMENU2X_OBJ=/root/gmenu2x-x8-obj \
bash rootfs-x8/build-gmenu2x.sh
```

The script applies `patches/gmenu2x-miyoo-x8.patch` if needed and produces
`gmenu2x` plus `skins/Default` and `translations/` in `X8_GMENU2X_DIST`
(md5 of the reference binary in the v23 artifacts:
`51eafe5a0155d0b836fb7f47f3fde343`; rebuilds differ only in build-id/path
metadata). `mnt/.volume.conf` volume 0..9 is mapped by the kernel compat
`/dev/miyoo_snd` to the F1C100s HP volume.

### RetroArch 1.22.2 with direct 32bpp X8 output

`patches/retroarch-1.22.2-x8-direct.patch` + `retroarch/sdl_rs90_gfx.c`
modify `gfx/drivers/sdl_rs90_gfx.c` (and `Makefile.miyoo` with `-DX8=1`):
`sdl_rs90` renders/scales into a software `vid->screen` (16bpp RGB565), while
`vid->display = SDL_SetVideoMode(320,240,32, SDL_HWSURFACE|SDL_FULLSCREEN)`
maps `/dev/fb0` directly; `x8_present()` converts RGB565 -> XRGB8888 with
bitwise operations in one pass and calls `SDL_Flip()`. The kernel MACC/DRM
then rotates and pillarboxes the logical 320x240 frame to 640x480 on the
480x800 panel. `build-retroarch-x8.sh` compiles the patched driver without
`-flto` (GCC 10.3 LTO ICE) and links against the existing Buildroot build
tree with the dynamic ARM musl toolchain from
`buildroot_x8/output-e2e/host/bin/arm-linux-*` (the static SDK binary cannot
load libretro `.so` cores). The build reproduces the reference binary md5
`c62643852b56f6933ac8523688e7d394` / sha256
`c0140cf01679eb8b10ee38d1418dae41b381f42fb307660221422e2baad1b5f1`
(`artifacts/retroarch-x8/retroarch-1.22.2-x8-direct`). Install it as
`/mnt/emus/retroarch/retroarch` (stock backup:
`retroarch.stock-miyoo`); tested config:
`audio_driver=alsa`, `audio_device=hw:0,0`, `audio_out_rate=32000`,
`audio_latency=128`, `video_driver=sdl_rs90`; PicoDrive tested with
`picodrive_sound_rate=32000` (and `renderer=accurate`, `frameskip=disabled`
at the moment).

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
- `kernel_x8/` — `Hedzin/kernel_x8`, branch `x8` (current gitlink
  `e847614cb`): mainline Linux 6.12 + X8 display/MACC/input/power/audio
  support;
- `GMenu2X_X8/` — `Hedzin/GMenu2X_X8`, branch `x8-port` (current
  gitlink `2703fe1`): legacy 800x480 X8 frontend;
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
  `SHA256SUMS`). For the legacy `ad54a5a31` kernel (kernel #14) used by this
  glibc pipeline the DTB sha256 was
  `05bc44a38a8a987a01f16dbacb541b5e79229e7417a98d419fe52972e0f7f741`; the
  older `audio-r30` DTB `3b5446f7…` was for `0523d7bd5`. The current
  `e847614cb` kernel adds MACC rotation and MiyooCFW compatibility (reference
  DTB: `artifacts/linux-macc/x8-kdrv-v23.dtb`).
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
