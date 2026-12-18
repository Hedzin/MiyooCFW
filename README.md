# MiyooCFW-X8

Fork of [MiyooCFW](https://github.com/TriForceX/MiyooCFW) for the **X8**
handheld (Allwinner F1C100s / suniv), branch `x8-port`.

This fork targets X8 only; other MiyooCFW consoles are not supported here
(use [upstream](https://github.com/TriForceX/MiyooCFW) for them).

This is the working repository for the X8 port: source changes, build scripts,
patches and component documentation live here (and in the X8 submodules below),
not in the research `files/` directory.

## X8 components

- `kernel_x8/` — mainline Linux 6.12 kernel with X8 support
  ([Hedzin/kernel_x8](https://github.com/Hedzin/kernel_x8), branch `x8`):
  sun4i-drm + Allwinner MACC hardware rotation and 2x pillarbox
  (logical 320x240 fb0 -> 640x480 centred on 480x800, async pageflip with
  double scratch buffer), MiyooCFW compatibility devices
  (`/dev/miyoo_snd`, `/dev/miyoo_kbd`, `/dev/miyoo_fb0`), `battery@1c23400`
  (`miyoo-battery`, mV), Miyoo-compatible keycodes/volume keys, second user
  SD slot `mmc0` in 1-bit mode (PF1-PF3), sun4i-codec backport + OSS/ALSA.
- `uboot_x8/` — mainline U-Boot v2023.01 with X8 support
  ([Hedzin/uboot_x8](https://github.com/Hedzin/uboot_x8), branch `x8`)
- `GMenu2X_X8/` — legacy 800x480 GMenu2X port
  ([Hedzin/GMenu2X_X8](https://github.com/Hedzin/GMenu2X_X8), branch `x8-port`);
  kept for the earlier Buildroot/minimal images and reference. The current
  MiyooCFW rootfs image uses **upstream MiyooCFW/gmenu2x** (`f11610a`, 320x240)
  with the minimal X8 patch `rootfs-x8/patches/gmenu2x-miyoo-x8.patch`
  (`bpp = 32`, swap on `/dev/mmcblk1p3`, no `SDL_FBCON_DONT_CLEAR`).
- `buildroot_x8/` — Buildroot fork for X8 based on
  [MiyooCFW/buildroot](https://github.com/MiyooCFW/buildroot)
  ([Hedzin/buildroot_x8](https://github.com/Hedzin/buildroot_x8), branch `master`);
  `configs/x8_musl_sdk_defconfig` syncs the SDK with our prebuilt
  `arm-buildroot-linux-musleabi` musl toolchain (GCC 10.3.0, musl 1.2.2);
  `configs/x8_musl_defconfig` builds the earlier minimal X8 firmware image
  (BusyBox + GMenu2X_X8 + retroarch/cores, pinned pre-MACC kernel).
- `rootfs-x8/` — MiyooCFW 2.0 rootfs overlay, patches and image builders:
  `build-miyoo-x8.sh` (canonical MiyooCFW-rootfs SD image),
  `build-gmenu2x.sh` (upstream MiyooCFW/gmenu2x + X8 patch),
  `build-retroarch-x8.sh` (RetroArch 1.22.2 direct 32bpp output),
  `patches/` and `retroarch/`.

The other submodules are upstream MiyooCFW components kept for reference.

## Status

Work in progress. The current image is built on the **MiyooCFW 2.0 musl
rootfs** (MiyooCFW 2.0 GMenu2X + minimal X8 patch, kernel_x8 with MACC
hardware rotation/pillarbox 640x480, ext4 rootfs/MAIN, swap) and boots and runs
on X8 hardware. A second user SD card is mounted at `/mnt/user` with its ROM
directories linked into `/mnt/roms`.

RetroArch 1.22.2 with a direct 32bpp XRGB8888 `sdl_rs90` driver (`rootfs-x8/
retroarch/`, built binary in research `artifacts/retroarch-x8/`) has been
tested on the device: Picodrive reaches ~60 FPS with sound enabled and
~2.7 ms present time; Genesis Plus GX is core-bound on ARM926. It is not yet
packaged into the v23 image (v23 still contains the stock MiyooCFW RetroArch).

## Building

All builds are done on Linux/WSL: `kernel_x8` cannot be checked out on
case-insensitive NTFS, so on Windows keep it uninitialized and work on the
WSL copy (for example `/root/kernel_x8`).

```sh
# 1. musl SDK (optional: prebuilt SDK also works)
cd buildroot_x8 && make x8_musl_sdk_defconfig && make sdk && cd ..

# 2. kernel_x8 (x8_defconfig) and uboot_x8 (x8_sd_defconfig), in WSL/Linux

# 3. upstream MiyooCFW/gmenu2x f11610a + minimal X8 patch (musl)
bash rootfs-x8/build-gmenu2x.sh

# 4. optional: RetroArch 1.22.2 with direct 32bpp X8 output
bash rootfs-x8/build-retroarch-x8.sh

# 5. MiyooCFW 2.0 musl rootfs SD image
bash rootfs-x8/build-miyoo-x8.sh
```

`rootfs-x8/build-miyoo-x8.sh` is the canonical builder for the current
MiyooCFW-rootfs SD image (p1 FAT32 BOOT 64 MiB, p2 ext4 rootfs 381 MiB,
p3 swap 256 MiB, p4 ext4 MAIN 771 MiB). It takes the extracted MiyooCFW musl
rootfs/MAIN trees, the patched upstream GMenu2X binary
(`/root/gmenu2x-x8-dist/gmenu2x`), `kernel_x8` and `uboot_x8`; paths and
partition layout are at the top of the script. It writes X8 `/etc/inittab`,
`/etc/init.d/rcS` (USB CDC-ACM console, user SD automount and ROM symlinks,
backlight/colmod/gamma restore) and `/etc/main`, plus minimal
`/mnt/.retroarch/retroarch.cfg`. See `rootfs-x8/README.md` for details.

The older `rootfs-x8/build-all.sh` pipeline (BusyBox + glibc SDL/GMenu2X +
minimal ext4 rootfs) is still available for the minimal glibc rootfs but is
not the current MiyooCFW-rootfs image.

### Full Buildroot firmware image

`buildroot_x8/configs/x8_musl_defconfig` builds a self-contained minimal X8
firmware end-to-end from source using the Buildroot internal toolchain
(GCC 10.3.0, musl 1.2.2, ARM926EJ-S soft-float, shared libraries):

```sh
cd buildroot_x8
make x8_musl_defconfig
make
# output/images/x8-buildroot.img (+ .gz, SHA256SUMS)
```

This Buildroot path is an earlier minimal-firmware variant (BusyBox +
GMenu2X_X8 800x480 + RetroArch cores, pinned pre-MACC kernel); it is not the
MiyooCFW 2.0 rootfs image, which is still built by
`rootfs-x8/build-miyoo-x8.sh`. See `buildroot_x8/board/x8/README.md` for
details.

## Documentation

See `rootfs-x8/README.md`, `kernel_x8/README.md`, `GMenu2X_X8/README.md`,
`uboot_x8/README.md` and `buildroot_x8/board/x8/README.md` for component
details and build instructions.
