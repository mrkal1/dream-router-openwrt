# Stock device dumps and runtime observations

Collect stock-device dumps over SSH into a local directory outside version
control (for example a git-ignored `dumps/` directory). Do not commit them:
they contain device-specific MAC and calibration data, config backups, and
password hashes.

## Recommended artifacts

- `ssh-info.txt` — kernel, cmdline, device-tree model/compatible, MTD table,
  partitions, `lsblk`, mounts, `fw_printenv`.
- `dmesg.txt` — stock boot kernel log.
- `device-extra.txt` — `/boot/firmware` and board config listing.
- NOR MTD partitions:
  - `mtd0-Preloader.bin` — `Preloader` (256 KiB)
  - `mtd1-ATF.bin` — `ATF` (128 KiB)
  - `mtd2-u-boot.bin` — `u-boot` (1.375 MiB)
  - `mtd3-u-boot-env.bin` — `u-boot-env` (64 KiB)
  - `mtd4-u-boot-env-2.bin` — `u-boot-env-2` (64 KiB)
  - `mtd5-Factory.bin` — `Factory` (256 KiB)
  - `mtd6-EEPROM.bin` — `EEPROM` (64 KiB)
  - `mtd7-config.bin` — `config` (5.8125 MiB, ext4)
- eMMC GPT partition 1 raw image (`kernel`, 64 MiB) and partition 2 raw image
  (`recovery`, 32 MiB).
- `uImage` and `uImage.bkp` — FIT images extracted from the eMMC partition 1
  ext4 filesystem via `debugfs`.

## Confirmed runtime details

- Device-tree compatible: `mediatek,mt7622-ac2600rfb1`, `mediatek,mt7622`.
- NOR MTD layout matches `ubnt-udr.dts` and the boot log:
  - mtd0 `Preloader` offset `0x0` size `0x40000`
  - mtd1 `ATF` offset `0x40000` size `0x20000`
  - mtd2 `u-boot` offset `0x60000` size `0x160000`
  - mtd3 `u-boot-env` offset `0x1c0000` size `0x10000`
  - mtd4 `u-boot-env-2` offset `0x1d0000` size `0x10000`
  - mtd5 `Factory` offset `0x1e0000` size `0x40000`
  - mtd6 `EEPROM` offset `0x220000` size `0x10000`
  - mtd7 `config` offset `0x230000` size `0x5d0000`
- eMMC GPT partitions and labels match the boot log. Partition 1 (`kernel`)
  holds `uImage` and `uImage.bkp`; both are FIT images with `kernel@1`,
  `ramdisk@1`, `fdt@1`, config `udr@1`, and `sha1,rsa2048` signatures.
- GPT partition 3 (`root`, 2 GiB) contains the ext4 root filesystem; its
  `/boot/firmware` holds `rootfs` / `rootfs.bkp` (not the FIT kernel).
- The `config` MTD partition is an ext4 filesystem containing `system.cfg`,
  `system.cfg.pre`, `version`, and `version.pre`; treat it as sensitive
  because it contains account password hashes.
- `Factory` and `EEPROM` contain radio calibration, precalibration, and MAC
  address data; treat them as device-specific.
- Recovery partition (`mmcblk0p2`) begins with an FDT/FIT structure.

## Next use

- Use the NOR backups to preserve/restore the stock bootloader/config and
  `Factory`/`EEPROM` data before any flash writes.
- Use the stock FIT images to inspect the signing/key layout as a reference
  for a U-Boot modification or custom OpenWrt FIT.
