# Installation, update, recovery, and limitations

This document covers the original Ubiquiti UniFi Dream Router (UDR, MT7622),
not the UDR7. The port keeps the stock eMMC partitions and stock
`uImage.bkp` fallback intact while booting OpenWrt entirely from the internal
eMMC: eMMC p1 holds the kernel FIT, p8 the squashfs rootfs, and p9 the ext4
overlay. The M.2 SSD is no longer required and can be removed. See
`openwrt-port.md` for implementation details and validation results, and
`hardware.md` for the serial console pinout.

## Prerequisites and backups

Before modifying a stock UDR, collect read-only backups outside version
control (for example in a git-ignored `dumps/` directory; see
`device-dumps.md`):

- all NOR MTD partitions (`Preloader`, `ATF`, `u-boot`, `u-boot-env*`,
  `Factory`, `EEPROM`, `config`); in particular keep `mtd2-u-boot.bin`
  (`u-boot` at NOR `0x60000`, 0x160000 bytes) for restoring the original
  bootloader
- the eMMC GPT table and stock partitions, especially p1 (`kernel`,
  including `uImage` and `uImage.bkp`), p3 (`root`), and p7 (`overlay`, the
  stock UniFi OS overlay). The eMMC OpenWrt layout shrinks p7 to 1 GiB and
  adds p8/p9 in the freed space; back up p7 if you want to retain any stock
  UniFi OS overlay state.
- if an M.2 SSD is installed with data you care about, back it up first; the
  eMMC-only installation does not use the SSD

A 3.3 V USB-UART adapter on the UDR serial header (115200 8N1; adapter TX to
UDR RX, adapter RX to UDR TX, GND to GND, leave adapter VCC disconnected) is
strongly recommended for U-Boot access and recovery.

The stock U-Boot verifies FIT signatures with a required key and rejects
unsigned OpenWrt images. Installation therefore requires the modified U-Boot
from `patches/uboot/`.

## Building OpenWrt

1. Prepare an OpenWrt checkout at the tested snapshot commit (`dad8b7a`) and
   apply the patch series:

   ```sh
   while read -r patch; do
   	git -C openwrt am "$PWD/patches/openwrt/$patch"
   done < patches/openwrt/series
   ```

   See `patches/README.md` for the patch order and contents.

2. Set up feeds and select the UDR target/profile:

   ```sh
   cd openwrt
   ./scripts/feeds update luci packages
   ./scripts/feeds install -a
   ```

   For the exact tested package selection, copy the saved build config
   before running `make defconfig`:

   ```sh
   cp ../configs/openwrt-udr.config .config
   make defconfig
   ```

   Alternatively select the following manually in `make menuconfig`:

   - Target: `MediaTek` / `MT7622`
   - Profile: `Ubiquiti UniFi Dream Router`
   - Enable the UDR package set: `smartmontools`, `fstrim`, `bluez-utils`,
     `kmod-btmtkuart`, PoE (`kmod-pse-realtek-mcu-i2c`, `ethtool-full`),
     display (`kmod-drm-panel-mipi-dbi`, `mipi-dbi-ubnt-udr`), audio, USB
     storage and LuCI. The device profile adds these to images, but selecting
     them in `.config` ensures they are built in a from-scratch tree.

3. Build:

   ```sh
   make defconfig
   make -j"$(nproc)"
   ```

   Artifacts:

   - `bin/targets/mediatek/mt7622/openwrt-mediatek-mt7622-ubnt_unifi-udr-squashfs-sysupgrade.bin`
     — standard sysupgrade tar containing the kernel-only FIT (`kernel`) and
     raw squashfs rootfs (`root`), used by `sysupgrade` and LuCI
   - `bin/targets/mediatek/mt7622/openwrt-mediatek-mt7622-ubnt_unifi-udr-initramfs-recovery.itb`
     — initramfs recovery image

### Building the modified U-Boot

Copy the UDR U-Boot GPL source (`u-boot-udr/`) to a build directory (for
example `uboot-work/`), apply the patch, and build the MT7622 UDR
configuration to produce `u-boot-mtk.bin`:

```sh
cp -a u-boot-udr uboot-work
patch -d uboot-work -p1 < patches/uboot/0001-uboot-udr-allow-unsigned-fit.patch
```

The resulting image must fit the stock `wr_uboot` limit of `0x160000` bytes
and use the MediaTek LK header magic `0x58881688` with load address
`0x41e00000`. See `openwrt-port.md` for implementation details.

## Flashing the modified U-Boot

At the stock U-Boot prompt (`MT7622 UDR #` on the serial console), verify the
environment and load the new U-Boot image over YMODEM at `0x4007FF28`, then
write it to NOR:

```text
MT7622 UDR # loady 0x4007FF28
# send u-boot-mtk.bin with your terminal's YMODEM sender
MT7622 UDR # run wr_uboot
MT7622 UDR # reset
```

`wr_uboot` checks the image size (`0x160000` max) and writes from `${loadaddr}`
to NOR offset `0x60000`. Keep your saved `u-boot` partition backup
(`mtd2-u-boot.bin`) safe before doing this; it is the only way back to the
stock bootloader without an external SPI programmer. The modified U-Boot only relaxes the required signature flag for
FIT verification and changes `bootkernel` to pass the OpenWrt eMMC root
arguments (`root=/dev/mmcblk0p8 rootfstype=squashfs rootwait`);
`bootkernelbkp` and the stock `uImage.bkp` path remain usable.

## Initial installation to the eMMC layout

The supported eMMC layout (16 GB eMMC, `/dev/mmcblk0`) is:

- p1 (`kernel`, ext4): `/uImage` kernel-only FIT and `/uImage.prev` previous
  FIT; stock `uImage.bkp` remains in the same filesystem
- p2 (`recovery`), p3 (`root`), p4 (`log`), p5 (`data`), p6 (`persistent`):
  stock UniFi OS partitions left untouched
- p7 (`overlay`): stock UniFi OS ext4 overlay, shrunk from ~5.6 GiB to 1 GiB
  to keep the stock fallback usable while freeing space
- p8 (`rootfs`): 128 MiB raw squashfs OpenWrt rootfs
- p9 (`rootfs_data`): remaining ~4.5 GiB ext4 OpenWrt overlay/config
- the M.2 SATA SSD is not used and can be removed

For a UDR already running this OpenWrt port on the eMMC layout, skip to
**Updates**.

For a fresh installation on stock firmware:

1. Back up the partitions as described above, including a filesystem backup
   of eMMC p7 (the stock overlay).
2. Prepare the eMMC layout from an OpenWrt initramfs recovery boot (see
   `openwrt-port.md` bring-up notes; the recovery ITB uses the `udr@1` FIT
   configuration): unmount p7, run `e2fsck -f /dev/mmcblk0p7` and shrink its
   ext4 filesystem to 1 GiB with `resize2fs`, then shrink GPT p7 to 1 GiB and
   create p8 (`rootfs`, 128 MiB) and p9 (`rootfs_data`, the rest up to the
   old p7 end) in the freed space with a GPT-aware partition tool such as
   `sfdisk`. Keep p1–p6 unchanged.
3. Write the squashfs `root` from the sysupgrade tar to `/dev/mmcblk0p8`,
   format `/dev/mmcblk0p9` as ext4 with label `rootfs_data` (`mkfs.ext4 -L
   rootfs_data`), and copy the sysupgrade tar's `kernel` FIT to eMMC p1
   `/uImage` (mount `/dev/mmcblk0p1` as ext4).
4. Build and flash the modified U-Boot with the eMMC bootargs as described
   above.
5. Reboot. `bootkernel` loads `/uImage` and passes
   `root=/dev/mmcblk0p8 rootfstype=squashfs rootwait`; OpenWrt's `fstools`
   mounts the ext4 `rootfs_data` partition on `/overlay` automatically. To
   migrate existing configuration/packages instead of starting fresh, copy the
   contents of the previous overlay (including the `.fs_state -> 2` symlink)
   into a fresh `rootfs_data` filesystem before first boot.

OpenWrt's default LAN interface is `192.168.1.1/24`; LuCI is reachable at the
router's LAN address (the tested configuration used HTTPS on a custom LAN
subnet). WAN defaults to DHCP.

### Migrating an existing SSD-based setup to eMMC

If the unit already uses an earlier SSD-backed overlay layout, shrink eMMC p7
to 1 GiB, create p8 `rootfs` and p9 `rootfs_data` in the freed space, write
the squashfs rootfs to p8, copy the previous overlay contents (including the
`.fs_state -> 2` symlink) to p9, and rebuild/flash U-Boot with
`root=/dev/mmcblk0p8`. Keep local backups of the previous GPT, U-Boot, and
overlay partitions before migrating.

## Updates

Use normal OpenWrt sysupgrade on the running router:

```sh
sysupgrade /tmp/sysupgrade.bin
```

or upload the sysupgrade tar through LuCI (`System -> Backup / Flash
Firmware`), or from the host repository root:

```sh
./scripts/deploy-udr.sh          # optionally --build
```

`platform.sh` validates the tar and kernel/rootfs magics, writes `root` to the
eMMC GPT `rootfs` partition (`/dev/mmcblk0p8`), copies the existing `/uImage`
to `/uImage.prev`, and atomically replaces `/uImage` with the new kernel FIT.
The eMMC `rootfs_data` overlay (`/dev/mmcblk0p9`: configuration, keys,
installed packages) is preserved untouched. A manual configuration backup can
always be made with `sysupgrade -b`.

## Recovery

### Boot to the stock UniFi OS fallback

At the U-Boot prompt:

```text
MT7622 UDR # run bootkernelbkp
```

`bootkernelbkp` loads the untouched eMMC `uImage.bkp` and boot args for the
stock rootfs. Alternatively remove/rename `/uImage` in eMMC p1 and let the
normal `bootcmd` fall through to `bootkernelbkp`.

### Recover OpenWrt without stock firmware

- If a new kernel fails to boot after sysupgrade, the previous OpenWrt kernel
  FIT is `/uImage.prev` on eMMC p1. Use the serial console to interrupt
  autoboot and boot the initramfs recovery ITB (or write it to `/uImage` with
  another Linux environment), then reinstall the desired sysupgrade image.
- The initramfs recovery image is
  `openwrt-mediatek-mt7622-ubnt_unifi-udr-initramfs-recovery.itb`; U-Boot's
  `emmcdualfitrecovery` path also remains available for the stock recovery
  layout. If the eMMC rootfs is damaged, the same initramfs image can rewrite
  p8 `rootfs` from a sysupgrade tar while keeping p9 `rootfs_data`.
- If OpenWrt boots but SSH/LuCI is misconfigured, serial console is available
  at `ttyS0` 115200 8N1; the overlay is preserved on `/dev/mmcblk0p9`.

### Restore original U-Boot and stock boot

With your saved original NOR `u-boot` backup (`mtd2-u-boot.bin`):

```text
MT7622 UDR # loady 0x4007FF28
# send mtd2-u-boot.bin over YMODEM (1,441,792 bytes = 0x160000)
MT7622 UDR # run wr_uboot
MT7622 UDR # reset
```

Then restore the stock eMMC p1 files (`uImage`/`uImage.bkp`) from the
pre-install backup if needed. Restoring stock U-Boot also restores stock FIT
signature enforcement. An external SPI flash programmer writing your full NOR
backup (`mtd0..mtd7-*.bin`, `u-boot` at `0x60000`) is the last-resort unbrick
path.

## Known limitations

- Only the original UDR is supported; UDR7 is a different platform.
- The stock bootloader rejects unsigned FIT images; the modified U-Boot is
  mandatory for OpenWrt boot.
- PoE is 2-pair 802.3af only: the driver caps each port at 15.4 W with a 40 W
  total budget. PoE+ and PoE++ are not rated on this board. Only LAN3/LAN4
  carry PoE; full 15.4 W load testing has not been verified (PD delivery has
  only been tested at light load). Empty-port status reporting from the MCU can
  report
  `delivering power` without a PD and should not be trusted without the
  `Actual Power` attribute.
- USB mass-storage end-to-end testing is pending because the UDR has no
  exposed USB ports; the xHCI host path is verified via internal CM102S USB
  audio.
- microSD media testing is pending; the `mmc1` controller and active-high CD
  GPIO52 are configured.
- Bluetooth is the MT7915 over UART3; U-Boot's `mtk_ble_adv` performs the
  power-on/reset and firmware load. The controller currently reports a
  generic default BD address rather than a per-board MAC; BLE advertising/GATT
  and BR/EDR pairing were not separately exercised.
  `bluez-utils` is in the image; `bluez-daemon`/`bluetoothctl` are not.
- The `thunder_grb` LED controller variant (secondary RGB controller present
  on some UDRs) is not implemented; the front HT52241 status ring is supported.
- The Realtek/Broadcom PSE MCU kernel patches are currently imported from
  `target/linux/realtek`; upstreaming them to a generic/shared location is
  future cleanup.
- Periodic TRIM is not scheduled automatically. `smartmontools` and `fstrim`
  are in the image; run `fstrim -av` manually or from cron as needed (this
  trims the eMMC overlay, and the SATA SSD if one is reinstalled).
- The eMMC layout reduces the stock p7 `overlay` partition to 1 GiB to fit
  OpenWrt p8/p9; back up the stock overlay contents before resizing. The M.2
  SSD is not required and can be removed.
- The RTC is restored at boot and saved by `sysfixtime` on shutdown; NTP sets
  the system clock but does not immediately rewrite the RTC on every NTP
  update.
- `sysupgrade` preserves the whole `rootfs_data` overlay, including installed
  packages; a factory-clean reset requires wiping/removing `rootfs_data`.
