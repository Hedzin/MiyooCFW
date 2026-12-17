# MiyooCFW-X8

Fork of [MiyooCFW](https://github.com/TriForceX/MiyooCFW) for the **X8**
handheld (Allwinner F1C100s / suniv), branch `x8-port`.

This fork targets X8 only; other MiyooCFW consoles are not supported here
(use [upstream](https://github.com/TriForceX/MiyooCFW) for them).

This is the working repository for the X8 port: source changes, build scripts
and component documentation live here (and in the X8 submodules below), not in
the research `files/` directory.

## X8 components

- `kernel_x8/` — mainline Linux 6.12 kernel with X8 support
  ([Hedzin/kernel_x8](https://github.com/Hedzin/kernel_x8), branch `x8`)
- `uboot_x8/` — mainline U-Boot v2023.01 with X8 support
  ([Hedzin/uboot_x8](https://github.com/Hedzin/uboot_x8), branch `x8`)
- `GMenu2X_X8/` — GMenu2X port for X8
  ([Hedzin/GMenu2X_X8](https://github.com/Hedzin/GMenu2X_X8), branch `x8-port`)
- `buildroot_x8/` — Buildroot fork for X8 based on
  [MiyooCFW/buildroot](https://github.com/MiyooCFW/buildroot)
  ([Hedzin/buildroot_x8](https://github.com/Hedzin/buildroot_x8), branch `master`);
  `configs/x8_musl_sdk_defconfig` syncs the SDK with our prebuilt
  `arm-buildroot-linux-musleabi` musl toolchain (GCC 10.3.0, musl 1.2.2);
  `configs/x8_musl_defconfig` builds a complete minimal X8 firmware image
  (kernel_x8 + uboot_x8 + BusyBox + SDL/GMenu2X_X8 + rootfs + SD image)
- `rootfs-x8/` — minimal X8 rootfs overlay and rootfs/SD image builders

The other submodules are upstream MiyooCFW components kept for reference.

## Status

Work in progress. The current image is built on the **MiyooCFW 2.0 musl
rootfs** (musl GMenu2X, kernel #14, ext4 rootfs/MAIN, swap) and boots and runs
on X8 hardware. The Linux 6.12 kernel (`kernel_x8`), GMenu2X_X8 frontend,
`buildroot_x8` SDK fork and `rootfs-x8` image builders are all part of this
repository.

## Building

All builds are done on Linux/WSL: `kernel_x8` cannot be checked out on
case-insensitive NTFS, so on Windows keep it uninitialized and work on the
WSL copy (for example `/root/kernel_x8`).

```sh
# 1. musl SDK (optional: prebuilt SDK also works)
cd buildroot_x8 && make x8_musl_sdk_defconfig && make sdk && cd ..

# 2. kernel_x8 (x8_defconfig) and uboot_x8 (x8_sd_defconfig), in WSL/Linux
# 3. musl GMenu2X binary from GMenu2X_X8 (branch x8-port)
# 4. MiyooCFW 2.0 musl rootfs SD image
bash rootfs-x8/build-miyoo-x8.sh
```

`rootfs-x8/build-miyoo-x8.sh` is the canonical builder for the current
MiyooCFW-rootfs SD image (p1 FAT32 BOOT 64 MiB, p2 ext4 rootfs 381 MiB,
p3 swap 256 MiB, p4 ext4 MAIN 771 MiB). It takes the extracted MiyooCFW musl
rootfs/MAIN trees, the musl GMenu2X binary, `kernel_x8` and `uboot_x8`;
paths and partition layout are at the top of the script. See
`rootfs-x8/README.md` for details.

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

It builds `kernel_x8` (`ad54a5a31`, `x8_defconfig`), `uboot_x8`
(`d1960099`, `x8_sd_defconfig`), BusyBox, SDL/SDL_ttf/freetype/libpng/DejaVu
and `GMenu2X_X8` (package `gmenu2x-x8`, from the sibling `../GMenu2X_X8`
submodule), with rootfs overlay `../rootfs-x8/rootfs`. The SD image uses the
same MBR layout as the MiyooCFW image (p1 FAT32 BOOT 64 MiB, p2 ext4 rootfs
381 MiB, p3 swap 256 MiB, p4 empty 771 MiB); p4 is not mounted by this
minimal rootfs. See `buildroot_x8/board/x8/README.md` for details.

Note: this Buildroot firmware is a minimal BusyBox+GMenu2X rootfs, not the
MiyooCFW 2.0 rootfs with retroarch/emulators; the MiyooCFW musl image is still
built by `rootfs-x8/build-miyoo-x8.sh`.

## Documentation

See `rootfs-x8/README.md`, `GMenu2X_X8/README.md`, `kernel_x8/README.md`,
`uboot_x8/README.md` and `buildroot_x8/board/x8/README.md` for component
details and build instructions.
