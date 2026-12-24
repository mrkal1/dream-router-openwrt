# OpenWrt on the UniFi Dream Router (UDR, original)

Research and porting notes for running OpenWrt on the original Ubiquiti UniFi
Dream Router (UDR), not the UDR7.

## Current status

- OpenWrt support for the original UDR is implemented and validated on
  hardware: standard squashfs rootfs + ext4 overlay entirely on the internal
  eMMC (p1 kernel FIT, p8 rootfs, p9 rootfs_data; stock `uImage.bkp` fallback
  and stock partitions preserved), sysupgrade/LuCI updates, full
  display/backlight, thermal/LM63 fan control, USB audio, PoE
  BCM59121 on LAN3/LAN4, Bluetooth over UART3, RGB LED ring, RTC/NTP, and
  SSD/eMMC SMART/TRIM. The M.2 SSD is optional and can be removed.
- The port requires a modified U-Boot because stock U-Boot enforces signed
  FIT images (`sha1,rsa2048:udr_mt7622`).
- See `docs/installation.md` for build, install, update, recovery and known
  limitations. Remaining upstreaming and validation items are listed in
  `docs/next-steps.md`.

## Repository contents

- `board1.png`, `board2.png` — UDR PCB photos (top/bottom).
- `bootlog.0` — serial console boot log from stock firmware.
- `ubootmenu.0` — U-Boot console capture (`help`, `printenv`, MMC commands).
- `docs/hardware.md` — hardware details and serial console header location.
- `docs/boot-process.md` — boot chain, NOR/eMMC layout, FIT signatures, and
  U-Boot environment.
- `docs/installation.md` — build, installation, updates, recovery, and known
  limitations.
- `docs/openwrt-port.md` — detailed port implementation and validation status.
- `docs/next-steps.md` — remaining upstreaming and validation items.
- `docs/device-dumps.md` — stock-device dump checklist and runtime findings.
- `docs/porting-plan.md` — initial porting plan and background notes.
- `patches/openwrt/` — clean, ordered OpenWrt support patch series
  (`series` lists the 10 patches).
- `patches/uboot/` — modified U-Boot GPL source patch (unsigned FIT support,
  OpenWrt eMMC bootargs, modern host build fixes).
- `patches/README.md` — patch series application instructions.
- `configs/openwrt-udr.config` — saved OpenWrt `.config` for the tested UDR
  build/package selection.
- `scripts/deploy-udr.sh` — host-side build/deploy helper for sysupgrade.
- `dumps/` — local, git-ignored backups of NOR/eMMC partitions and device
  data (not part of the repository).
- `u-boot-udr/` — Ubiquiti UDR U-Boot GPL source (external submodule).
- `gpl/` — ignored local GPL sources and extracted kernel/U-Boot trees.

## GPL source layout (local, ignored)

`gpl/UDR/` contains the downloaded checksum-verified archives:

- `UDR-3.0.13-GPL.tar.gz`
- `linux-udr-3.0.13.tar.gz`
- `linux-udr-2.2.12.tar.gz`

Extracted trees currently include:

- `gpl/linux-udr-3.0.13/linux-mediatek-4.4.198-ui-mtk/`
- `gpl/uboot-3.0.13/u-boot/`

The key vendor device tree is:

```text
gpl/linux-udr-3.0.13/linux-mediatek-4.4.198-ui-mtk/arch/arm64/boot/dts/mediatek/ubnt-udr.dts
```

## Next steps

1. Review and submit the split OpenWrt and U-Boot patch series upstream.
2. Replace the duplicated Realtek PSE MCU patches with a shared/generic
   location and continue cleaning up target-specific helpers.
3. Validate the hardware-blocked items when access is available: USB
   mass storage and microSD media; optional full 15.4 W PoE load testing.
4. See `docs/installation.md` for build, installation and recovery details.
