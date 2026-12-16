# MiyooCFW-X8

Fork of [MiyooCFW](https://github.com/TriForceX/MiyooCFW) for the **X8**
handheld (Allwinner F1C100s / suniv), branch `x8-port`.

This fork targets X8 only; other MiyooCFW consoles are not supported here
(use [upstream](https://github.com/TriForceX/MiyooCFW) for them).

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
  `arm-buildroot-linux-musleabi` musl toolchain (GCC 10.3.0, musl 1.2.2)
- `rootfs-x8/` — minimal X8 rootfs overlay and rootfs/SD image builders

The other submodules are upstream MiyooCFW components kept for reference.

## Status

Work in progress. The Linux 6.12 kernel, GMenu2X_X8 frontend and rootfs/SD
image currently boot and run on X8 hardware.

## Building

From a Linux/WSL checkout with the X8 submodules initialized:

```sh
git submodule update --init uboot_x8 kernel_x8 GMenu2X_X8
bash rootfs-x8/build-all.sh
```

This builds U-Boot (`uboot_x8`), the kernel (`kernel_x8`), BusyBox, the
SDL/GMenu2X runtime, the rootfs and the SD image into `out/`. See
`rootfs-x8/README.md` for prerequisites, individual scripts and overrides.

## Documentation

See `rootfs-x8/README.md`, `GMenu2X_X8/README.md`, `kernel_x8/README.md` and
`uboot_x8/README.md` for component details and build instructions.
