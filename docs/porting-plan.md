# OpenWrt porting plan (draft)

## 1. Backups and baseline data

Before any flash writes:

- Back up all 8 MB of NOR (or at minimum `Preloader`, `ATF`, `u-boot`,
  `u-boot-env*`, `Factory`, `EEPROM`, `config`).
- Back up the eMMC GPT and the `kernel` partition (`uImage`/`uImage.bkp`),
  plus `boot0`/`boot1`/`rpmb` if practical.
- Preserve `Factory` and `EEPROM` contents in particular: they likely contain
  MAC addresses and radio calibration data.
- Keep a known stock recovery path (serial + Ubiquiti recovery image) and an
  external SPI flash programmer option for unbricking.

Useful read-only collection from UniFi OS SSH:

```sh
cat /proc/mtd
for d in /sys/class/mtd/mtd*; do
  echo "$(basename $d): $(cat $d/name) offset=$(cat $d/offset) size=$(cat $d/size)"
done
dd if=/dev/mtd5 of=/tmp/mtd5-factory.bin bs=4096
dd if=/dev/mtd6 of=/tmp/mtd6-eeprom.bin bs=4096
dd if=/dev/mtd7 of=/tmp/mtd7-config.bin bs=4096
```

(Exact dump command should be verified against actual MTD device names and
sizes before running.)

## 2. Mainline OpenWrt device support

Start from OpenWrt `mediatek/mt7622` and the existing Ubiquiti UniFi 6 LR
support, then port from the vendor DTS
`gpl/linux-udr-3.0.13/.../arch/arm64/boot/dts/mediatek/ubnt-udr.dts`.

Likely work items:

- Add `mt7622-ubnt-unifi-udr.dts` (or similar) under
  `target/linux/mediatek/dts/`.
  - Memory node: vendor DT says `0x40000000` + `0x3F000000`, but stock
    U-Boot patches the DT and Linux sees ~2 GB; determine exact mainline
    memory/reserved layout from a booted kernel DT or U-Boot source.
  - NOR partitions matching boot-log layout (8 MB).
  - eMMC (`mmc0`, non-removable, HS200) and microSD (`mmc1`, GPIO52 CD).
  - MT7531 DSA/switch ports (`llllw`) and GPHY definitions.
  - PCIe0 MT7915 node + MT7622 built-in WMAC + EEPROM/calibration NVMEM
    mapping.
  - I2C devices: RTC `s35390a`, LM63 fan/temp sensor, PoE `bcm59121`, LED
    controllers (`ht52241`, `thunder_grb`).
  - UART0 console and UART3 Bluetooth, USB, SATA, PWM backlight, SPI1
    ST7735 display, reset key.
- Add device profile in `target/linux/mediatek/image/mt7622.mk`
  (packages: `kmod-mt7915-firmware`, any required switch/PHY/display/RTC
  drivers).
- Add `uboot-envtools` handling for the NOR env partitions.
- Determine initial support scope: Ethernet + Wi-Fi + eMMC/SD first; display,
  PoE, LED MCU, fan control, Bluetooth and audio can be follow-up work.

## 3. Bootloader strategy

Stock U-Boot rejects unsigned FIT images due to `CONFIG_FIT_SIGNATURE` +
required `udr_mt7622` key.

Options:

1. **U-Boot mod (preferred):**
   - Adapt OpenWrt `uboot-mediatek` / vendor U-Boot for UDR (DDR init,
     MT6380 PMIC, ST7735 init, BT power-on if needed, MAC/EEPROM handling).
   - Boot OpenWrt FIT image from eMMC/SD/NOR or TFTP.
   - Flash via stock U-Boot's existing TFTP/`wr_uboot` path or serial/external
     programmer during bring-up.
   - Remember stock `wr_uboot` writes up to `0x160000` bytes at NOR `0x60000`.

2. **Alternative chain-loading / research path:**
   - Stock U-Boot has `go`, `loadb`/`loadx`/`loady`, `tftpboot`, `snor`,
     `mmc` — useful for loading a test payload, but not a replacement for a
     proper OpenWrt boot flow.

## 4. Bring-up and validation

1. Build an initramfs-only OpenWrt image first; boot from RAM/TFTP, avoid
   writing flash.
2. Verify serial console, CPU, RAM, eMMC, microSD, MT7531 ports (WAN/LAN),
   PCIe MT7915, built-in Wi-Fi, RTC, I2C devices.
3. Validate sysupgrade and recovery path on the chosen persistent storage.
4. Document unbrick/recovery procedure before declaring usable.
