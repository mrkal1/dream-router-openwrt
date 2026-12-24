# Next steps / roadmap

Current baseline: OpenWrt boots entirely from the internal eMMC with a
kernel-only FIT on p1 (`/uImage`), squashfs rootfs on p8 (`rootfs`), and ext4
overlay on p9 (`rootfs_data`), while preserving stock partitions and the stock
`uImage.bkp` fallback. The M.2 SSD is optional and can be removed. Front
ST7735 display/backlight, HT52241 LED ring, LM63 hardware fan control, USB
audio, PoE, Bluetooth, RTC/NTP, and storage health/TRIM are supported.

## Upstreaming and cleanup

- Submit the split OpenWrt and U-Boot patch series upstream.
- Replace the duplicated Realtek PSE MCU backport patches with a shared or
  generic location and continue cleaning up target-specific helpers.
- Add and verify default LED and network configuration for the device profile.
- Implement the `thunder_grb` LED controller variant if needed.

## Hardware validation still pending

- USB mass-storage end-to-end validation (the UDR has no exposed USB ports;
  the xHCI and internal USB audio path are verified).
- microSD media detection and read/write validation.
- Optional full 15.4 W PoE load validation (PD delivery has been tested at
  light load only).

## Notes

- See `docs/installation.md` for build, installation, update, and recovery.
- `sysupgrade` preserves the `rootfs_data` overlay; a factory-clean reset
  requires wiping it.
- Periodic TRIM is not scheduled automatically; run `fstrim -av` manually or
  from cron if desired.
