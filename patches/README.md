# Patches

The UDR support is split into two patch sets because they apply to different
trees:

- `openwrt/` — OpenWrt target, kernel, package, base-files and bootloader
  environment support for the original Ubiquiti UniFi Dream Router (UDR).
  The patches are generated with `git format-patch` and are listed in
  `openwrt/series`. They apply on top of the local OpenWrt snapshot commit
  `dad8b7a` (the checked-out `openwrt/` tree, ignored by this repository).
- `uboot/` — changes to Ubiquiti's UDR U-Boot GPL source: allow unsigned FIT
  images with valid hashes, pass the OpenWrt eMMC root args, and fix the
  build with modern host tools. `uboot/series` lists the patch.

## Applying the OpenWrt series

From the repository root, with a clean OpenWrt checkout at the base commit:

```sh
while read -r patch; do
	git -C openwrt am "$PWD/patches/openwrt/$patch"
done < patches/openwrt/series
```

The series is ordered as:

1. `arm64: dts: mediatek: mt7622: add Ubiquiti UniFi Dream Router` — board DTS.
2. `leds: add driver for Ubiquiti HT52241 LED ring` — multicolor LED driver,
   DT binding, and kernel Kconfig/Makefile patch.
3. `mediatek: backport Realtek PSE MCU support` — Realtek/Broadcom PSE MCU
   kernel patches imported from `target/linux/realtek` (upstream work by
   Jonas Jelonek, Russell Senior, John Audia and Paul Spooren), plus kmod
   target allowlisting.
4. `net: pse-pd: add raw-I2C Gen1 and Ubiquiti UDR variant` — raw-I2C Gen1
   compatible and UDR 802.3af 15.4 W/port board variant.
5. `bluetooth: btmtkuart: add MediaTek MT7915 Bluetooth support` — UART3
   MT7915 serdev flow-control support.
6. `mediatek: mt7622: add UDR display and backlight support` — ST7735
   `panel-mipi-dbi` firmware package, DRM client library kmod, and inverted
   PWM polarity patch.
7. `mediatek: mt7622: use LM63 hardware fan control on UDR` — one-shot LM63
   lookup-table programming and automatic fan control.
8. `mediatek: mt7622: add UDR sysupgrade support` — kernel FIT on eMMC p1 and
   raw squashfs rootfs on eMMC p8 (`rootfs`), preserving the p9
   (`rootfs_data`) overlay.
9. `uboot-envtools: add Ubiquiti UniFi Dream Router environment` — MTD3
   u-boot-env configuration.
10. `mediatek: mt7622: add Ubiquiti UniFi Dream Router device profile` —
    image/profile, package selection, and mt7622 kernel config.

## Applying the U-Boot patch

Copy or extract the UDR U-Boot GPL source into a build directory, then apply
the patch with `git apply` or `patch -p1`:

```sh
patch -d uboot-work/u-boot -p1 < patches/uboot/0001-uboot-udr-allow-unsigned-fit.patch
```

The U-Boot build needs a cross toolchain; the modified image is flashed to the
NOR `u-boot` partition at `0x60000` via the stock U-Boot `loady`/`run wr_uboot`
path described in `docs/installation.md`.
