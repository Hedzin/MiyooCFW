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
  (`miyoo-battery`, mV), Miyoo-compatible keycodes, x8-input always scans the
  ADC ladder alongside the key matrix so RESET/MENU + D-pad combos are
  recognized and suppressed from evdev, `miyoo-daemon` hotkey reporting via
  `/dev/miyoo_kbd`, volume 0..9 -> HP volume via `/dev/miyoo_snd`, second user
  SD slot `mmc0` in 1-bit mode (PF1-PF3), sun4i-codec backport + OSS/ALSA.
  Hotkey code commits: `b71cc068`, `0850582e`; current pin `1891f18c4`
  (README-only documentation commit on top of `0850582e`).
- `uboot_x8/` — mainline U-Boot v2023.01 with X8 support
  ([Hedzin/uboot_x8](https://github.com/Hedzin/uboot_x8), branch `x8`)
- `GMenu2X_X8/` — legacy 800x480 GMenu2X port
  ([Hedzin/GMenu2X_X8](https://github.com/Hedzin/GMenu2X_X8), branch `x8-port`);
  kept for the earlier minimal images and reference. The current canonical
  Buildroot image uses **upstream MiyooCFW/gmenu2x** (`f11610ab`, 320x240)
  with the minimal X8 patch `buildroot_x8/package/miyoo/gmenu2x/0001-x8-platform-tweaks.patch`
  (`bpp = 32`, swap on `/dev/mmcblk1p3`, no `SDL_FBCON_DONT_CLEAR`).
- `buildroot_x8/` — Buildroot fork for X8 based on
  [MiyooCFW/buildroot](https://github.com/MiyooCFW/buildroot)
  ([Hedzin/buildroot_x8](https://github.com/Hedzin/buildroot_x8), branch `master`);
  `configs/x8_musl_sdk_defconfig` syncs the SDK with our prebuilt
  `arm-buildroot-linux-musleabi` musl toolchain (GCC 10.3.0, musl 1.2.2);
  `configs/x8_musl_defconfig` builds the **canonical full X8 image**:
  kernel_x8, uboot_x8, BusyBox, upstream GMenu2X, 78 libretro cores,
  RetroArch 1.22.2, 7 standalone IPKs, MiyooCFW apps (commander/st/sdlbook/
  joymap/espeak), FFmpeg/opkg/USB gadget stack and `miyoo-daemon`.
- `rootfs-x8/` — rootfs overlay (`rootfs-x8/rootfs` is used by Buildroot via
  `BR2_ROOTFS_OVERLAY`), plus legacy builders kept for reference:
  `build-miyoo-x8.sh`, `build-gmenu2x.sh`, `build-retroarch-x8.sh`,
  `patches/`, `retroarch/`. `rootfs-x8/rootfs/etc/main` starts
  `/usr/bin/daemon` once before the GMenu2X loop.

The other submodules are upstream MiyooCFW components kept for reference.

## Status

Work in progress. The current canonical image is built by **Buildroot**
(`buildroot_x8`, `make x8_musl_defconfig && make`) and boots on X8 hardware
(kernel_x8 with MACC hardware rotation/pillarbox 640x480, ext4 rootfs/MAIN,
swap, second user SD at `/mnt/user` with links in `/mnt/roms`).

Implemented and tested on the device in the current Buildroot image:

- Buildroot-synchronized startup (`/etc/main`, boot-logo, fbcon rotation fix),
  `miyooctl`, apps commander/st/sdlbook/joymap/espeak;
- FFmpeg 3.1 (ffplay/ffprobe, X264/Opus, video recording), opkg + dialog +
  shellect + bash/python3, USB gadget modes serial/MTP/HID via `usb-mode`;
- 78 libretro core `.so` files (including arduous, mrboom, pcsx_rearmed,
  picodrive, scummvm + scummvm_heavy/legacy, tic80) and the minimal
  `.retroarch/retroarch.cfg` (`sdl_rs90` video, ALSA audio, SDL input);
- `miyoo-daemon` started from `/etc/main`: volume/backlight hotkeys, app kill,
  screenshot actions (`fbgrab`/`fbcat`), battery warning; kernel hotkeys via
  `/dev/miyoo_kbd` with RESET+MENU combos suppressed from evdev;
- `RetroArch 1.22.2` with direct 32bpp `sdl_rs90` output; `mrboom` and
  `scummvm` verified with video/audio, other cores require real ROMs.

Known/unverified: `tic80` SIGSEGV on core unload without content; real-ROM
launch for pcsx_rearmed/picodrive/arduous; OSD graphics are not implemented
(see `buildroot_x8/board/x8/README.md`: GMenu2X popup uses SELECT+L1/R1 which
is not physically possible on the X8 ADC ladder, and daemon `MIYOO_FB0_PUT_OSD`
is a no-op in both upstream MiyooCFW kernel and X8 compat); `espeak` direct
ALSA output hangs while WAV synthesis works; GMenu2X reads
`/mnt/gmenu2x/gmenu2x.conf` (absent in image) so it uses default
`backlightTimeout=30` and dims after 30 s despite `/usr/share/gmenu2x/gmenu2x.conf`.

## Building

All builds are done on Linux/WSL: `kernel_x8` cannot be checked out on
case-insensitive NTFS, so on Windows keep it uninitialized and work on the
WSL copy (for example `/root/kernel_x8`). The canonical build method is the
Buildroot image synchronized with MiyooCFW:

```sh
cd buildroot_x8
make x8_musl_defconfig
make O=output-e2e        # or plain `make` with the default output directory
# output/images/x8-buildroot.img (+ .gz, SHA256SUMS)
```

`configs/x8_musl_defconfig` pins `kernel_x8` (GitHub tarball), `uboot_x8`,
upstream `MiyooCFW/gmenu2x`, RetroArch and libretro packages. The resulting
image contains:

- p1 FAT32 `BOOT` (64 MiB): `zImage`, `suniv-f1c100s-x8.dtb`,
  `extlinux/extlinux.conf`, `options.cfg`, `ipk_install.sh`;
- p2 ext4 `rootfs` (381 MiB): musl rootfs + X8 overlay (`/etc/main` starts
  `daemon`, `rcS` configures USB gadget / user SD / panel settings);
- p3 swap (256 MiB);
- p4 ext4 `MAIN` (771 MiB): GMenu2X, 78 libretro cores, RetroArch configs,
  7 standalone IPKs, apps, manuals, icons, `ffmpeg` configs and links.

Legacy/reference builders in `rootfs-x8/` (`build-miyoo-x8.sh`,
`build-gmenu2x.sh`, `build-retroarch-x8.sh`, `build-all.sh`) are kept for
reference/fallback and are not the canonical image path.

See `buildroot_x8/board/x8/README.md` for the full Buildroot image
description and `rootfs-x8/README.md` for the overlay/legacy builders.

## Documentation

See `rootfs-x8/README.md`, `kernel_x8/README.md`,
`buildroot_x8/board/x8/README.md`, `buildroot_x8/configs/x8_musl_defconfig`
and `uboot_x8/README.md` for component details and build instructions.
The legacy 800x480 GMenu2X port is documented in `GMenu2X_X8/README.md`.

### Hotkeys and OSD (MiyooCFW compatibility)

- Global hotkeys are handled like upstream MiyooCFW: `x8-input` detects
  RESET/MENU + matrix key combos, suppresses them from evdev and reports the
  hotkey index through `/dev/miyoo_kbd`; `miyoo-daemon` performs volume
  (Up/Down), backlight (Left/Right), kill/screenshot actions and writes
  `/mnt/.volume.conf`, `/mnt/.backlight.conf`, `/mnt/.date.conf`.
- GMenu2X keeps its upstream popup OSD (`setVolume/setBacklight(..., true)`,
  drawSlider), which in MiyooCFW is invoked in-menu via SELECT+L1 (volume) or
  SELECT+R1 (brightness). On X8 SELECT/L1/R1 share one ADC resistor ladder
  and cannot be pressed simultaneously; GMenu2X `/mnt/gmenu2x/input.conf` also
  has no default `volup/voldown/backlight` mappings.
- `miyoo-daemon` requests OSD through `MIYOO_FB0_PUT_OSD`, but this ioctl is
  an empty stub in upstream MiyooCFW framebuffer drivers and a no-op in
  `x8_miyoo_compat`; therefore OSD graphics are not implemented in either
  target. Raw X8 VOL+/VOL- keys step volume directly in `x8-input` via
  `x8_miyoo_volume_step()`.
