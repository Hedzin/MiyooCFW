# X8 board rootfs overlay

Minimal rootfs startup files for the X8 port, adapted from MiyooCFW
`board/miyoo/rootfs` with the same `HOME=/mnt`, `BOOTDIR=/boot`, `ROMS=/roms`,
`/mnt/autoexec.sh`, `/tmp/frontend.active` and `/mnt/.backlight.conf`
conventions.

- `etc/inittab` starts GMenu2X on `tty1` via `/etc/main` with respawn and keeps
  the USB CDC-ACM debug shell on `ttyGS0`.
- `etc/init.d/rcS` mounts proc/sys/devtmpfs, volatile `/tmp` (tmpfs, 2 MiB),
  read-only FAT boot partition at `/boot`, and configures the USB CDC-ACM
  gadget before init starts the frontend.
- `etc/main` restores backlight brightness, runs optional `/mnt/autoexec.sh`,
  detaches fbcon from `/dev/fb0`, starts `/mnt/gmenu2x/gmenu2x`, and uses
  `/boot/options.cfg` (`DEBUG=1`, `DEBUG_GMENU2X=1`) for logging.
- `sbin/poweroff` and `sbin/reboot` implement sync → remount `/` read-only →
  `busybox poweroff/reboot -f` for the X8 power MCU latch.

Buildroot integration for the full X8 image is still to be wired up; these
files match the deployed X8 rootfs on kernel 6.12 #28.
