# OpenWrt port notes

## Patch series

OpenWrt support is split into a clean, ordered format-patch series under
`patches/openwrt/` (see `patches/README.md` for apply instructions and patch
descriptions):

- `0001` — `mt7622-ubnt-unifi-udr.dts` board DTS, including the ST7735 SPI
  display and PWM backlight, BCM59121 PSE MCU node, 54 V PoE supply
  regulator, MT7531 PHY `pses` links for LAN3/LAN4, and UART3 Bluetooth
  serdev; kernel command line is left to U-Boot
- `0002` — HT52241 front LED ring driver, DT binding
  (`files/Documentation/devicetree/bindings/leds/ubiquiti,ht52241.yaml`) and
  `patches-6.18/951-*` Kconfig/Makefile integration
- `0003` — Realtek/Broadcom PSE MCU kernel patches `816-*`, `817-*`, `899-*`
  imported from `target/linux/realtek`, plus `package/kernel/linux/modules/pse-pd.mk`
  allowing `kmod-pse-realtek-mcu` and `kmod-pse-realtek-mcu-i2c` on
  `TARGET_mediatek_mt7622`
- `0004` — `818-*` raw-I2C Gen1 compatible and `905-*` UDR 15.4 W/port +
  40 W budget board variant
- `0005` — `915-bluetooth-btmtkuart-add-mt7915-bluetooth.patch` MediaTek
  MT7915 Bluetooth serdev support (standalone UART3 interface with hardware
  RTS/CTS flow control, 921600 baud)
- `0006` — UDR display/backlight support: `mipi-dbi-ubnt-udr` firmware
  package and `ubnt,udr-lcd.txt` ST7735 init sequence, `kmod-drm-client-lib`
  in `package/kernel/linux/modules/video.mk`, and
  `979-pwm-mediatek-support-inverted-polarity.patch` for the active-low PWM
  backlight
- `0007` — `base-files/etc/init.d/udr-fan` one-shot LM63 hardware automatic
  fan control setup
- `0008` — `base-files/lib/upgrade/platform.sh` UDR sysupgrade handling
  (eMMC rootfs partition + eMMC kernel FIT exchange, preserving the overlay)
- `0009` — `uboot-envtools` env config for the UDR `u-boot-env` MTD partition
- `0010` — `ubnt_unifi-udr` device profile (`squashfs-sysupgrade.bin` tar with
  kernel FIT + squashfs rootfs and initramfs recovery), UDR package set
  (display/backlight, Wi-Fi, Bluetooth, PoE, SSD/eMMC tools, audio, USB
  storage, LuCI) and `config-6.18` (AHCI, LED, DRM/fbdev and framebuffer
  console)

The U-Boot GPL source change lives in
`patches/uboot/0001-uboot-udr-allow-unsigned-fit.patch`.

The DTS syntax-checks cleanly with the host `cpp` + `dtc` against the
prepared Linux 6.18.68 source tree.

## DTS scope (initial draft)

Implemented/described:

- 2 GB RAM (`0x40000000` + `0x80000000`) matching the stock runtime DT
- NOR flash layout matching stock `/proc/mtd`:
  `Preloader`, `ATF`, `u-boot`, `u-boot-env`, `u-boot-env-2`, `Factory`,
  `EEPROM`, `config`
- `Factory` NVMEM cells `eeprom_factory_0` (`0x0`, `0x4da8`) and
  `eeprom_factory_20000` (`0x20000`, `0xe00`)
- `EEPROM` NVMEM cells for MACs at offsets `0x0` and `0x6`
- MT7531 switch: ports 0–3 `lan1`–`lan4`, port 4 `wan`, port 6 CPU at
  2500base-x; WAN/LAN mapping matches `udr-eccc.json`
- MT7622 eMMC (`mmc0`, HS200) and microSD (`mmc1`, CD GPIO52 active-high
  with pull-up)
- PCIe0 MT7915 (`wmac1`) and built-in MT7622 WMAC (`wmac`) with Factory/
  EEPROM NVMEM references
- I2C0 RTC `sii,s35390a` at `0x30` and LM63 fan/temp monitor at `0x4c`
- SATA/AHCI enabled for the optional internal M.2 SSD (not used by the current eMMC installation)
- USB (`ssusb`/`u3phy`, internal xHCI bus with CM102S USB audio; no exposed
  external USB ports), UART0 console, UART3 Bluetooth, watchdog, PMIC bus
- Reset button GPIO0 active-low
- Front ST7735 80x160 display on SPI1 (`panel-mipi-dbi-spi`) and PWM
  backlight (`pwm-backlight`, inverted polarity)
- PoE controller (`ethernet-pse@20`): Nuvoton M05xx LAN MCU fronting a
  BCM59121 at I2C0 `0x20`, reset GPIO68 active-high, 54 V/40 W fixed supply
  regulator, two PSE PIs, and MT7531 PHY `pses` links for LAN3/LAN4
- Bluetooth: MT7915 Bluetooth controller on UART3 (pins 79–82, RTS/CTS/TXD/
  RXD), exposed as a `mediatek,mt7915-bluetooth` serdev child with default
  and runtime pin states

Not yet implemented (deferred):

- Thunder LED ring controller variant (`thunder_grb`)

## Build artifacts

The OpenWrt build produces:

- `openwrt/bin/targets/mediatek/mt7622/openwrt-mediatek-mt7622-ubnt_unifi-udr-squashfs-sysupgrade.bin`
  — standard tar sysupgrade image with `kernel` (kernel-only FIT, config
  `udr@1`), `root` (squashfs rootfs), and fwtool metadata; used by
  `sysupgrade` and LuCI
- `openwrt/bin/targets/mediatek/mt7622/openwrt-mediatek-mt7622-ubnt_unifi-udr-initramfs-recovery.itb`
  — initramfs recovery image with kernel + initrd + FDT

The kernel FIT contains `kernel-1` and `fdt-1` with hashes, no signatures,
and default configuration `udr@1` matching stock U-Boot's `fitbootconf`.

A clean from-scratch build with `configs/openwrt-udr.config` completes
successfully, and the resulting sysupgrade image has been deployed and
smoke-tested on the UDR (overlay/config preserved, `/uImage.prev` created,
fan automatic mode active, LED/display/Bluetooth/Wi-Fi/audio and storage
tools present).

## Bootloader work

A modified U-Boot is built from the `u-boot-udr/` GPL source:

- Removed `required = "image";` from the U-Boot signing key nodes in
  `arch/arm/dts/mt7622_ubnt.dts`, so unsigned FIT images with valid hashes
  can boot while keeping the rest of the stock boot flow.
- Added host-build fixes for modern Linux/host headers/tools (`.gitignore`
  omitted the bundled `libgcc.a`, so `USE_PRIVATE_LIBGCC=yes` is used, and
  the unnecessary `examples` directory is not built).
- UDR-specific `bootkernel` now uses `bootargsopenwrt` with
  `root=/dev/mmcblk0p8 rootfstype=squashfs rootwait`; `bootkernelbkp` still
  uses the stock `rootargsemmcdual0`/`uImage.bkp` path so the stock UniFi OS
  fallback remains bootable.
- Output: `u-boot-mtk.bin` (MediaTek LK header magic `0x58881688`, load
  address `0x41e00000`).
- Patch: `patches/uboot/0001-uboot-udr-allow-unsigned-fit.patch`.

The image is flashed to NOR `u-boot` at `0x60000` via U-Boot `loady`
(YMODEM) + `run wr_uboot` and verified:

- Preloader loads the rebuilt U-Boot payload correctly.
- OpenWrt boots with `root=/dev/mmcblk0p8 rootfstype=squashfs rootwait`.
- Stock `uImage.bkp` boots from U-Boot with the stock kernel command line
  (`root=rootfs.bkp`, optionally `rdinit=/bin/sh` for a safe shell) and starts
  Linux 4.4.198-ui-mtk.

## Bring-up validation (OpenWrt initramfs)

OpenWrt initramfs (`openwrt-mediatek-mt7622-ubnt_unifi-udr-initramfs-recovery.itb`)
was copied to eMMC partition 1 as `/uImage` and booted by the modified U-Boot
from RAM. Verified working:

- Serial console, OpenWrt initramfs boot, procd/preinit
- MT7531 DSA switch: `lan1`–`lan4` and `wan`, link up, WAN DHCP works
- MAC addresses read from `EEPROM`
- MT7622 2.4 GHz (`wl0`) and MT7915 5 GHz (`wl1`) radios initialize; both
  AP interfaces start (`wl0-ap0` HT20 2.4 GHz, `wl1-ap0` HE80 5 GHz)
- MT7915 precalibration data loaded from Factory offset `0x20e10`
  (fixed "missing precal data" warning)
- eMMC detected (16 GB, 7 GPT partitions)
- M.2 SATA SSD detected (`/dev/sda`, partitions `sda1/sda2/sda5`) after
  enabling `CONFIG_AHCI_MTK=y`
- External S35390A RTC at I2C `0x30` registered as `rtc0`
- LM63 fan controller at I2C `0x4c`; `udr-fan` init script sets up LM63
  hardware automatic fan control (fan reading verified non-zero, ~1–6k RPM depending on PWM);
  curve steps, hysteresis, and load behavior are validated below
- USB XHCI module included (`kmod-usb-xhci-mtk`); internal CM102S audio
  enumerates and binds to `snd-usb-audio` (see USB and microSD below)
- `lm-sensors` package added to image profile (with `libsensors5`,
  `sysfsutils`, `libsysfs2`); `sensors` reports MT7615/MT7915/CPU thermal
  zones and LM63 fan RPM/temperature/PWM (`fan1 ~1076 RPM`, `temp1 ~42°C`)
- Front ST7735 display brought up via DRM `panel-mipi-dbi`:
  `/dev/fb0` is 80x160 RGB565, `fbcon` console active, backlight exposed at
  `/sys/class/backlight/backlight` with brightness 0..10 (default 8);
  visual quadrant test confirmed correct colors/orientation, brightness 0
  fully off, 8 bright, 10 max

Remaining work:

- Thunder LED ring controller variant (`thunder_grb`)
- USB mass-storage end-to-end test and microSD media test (hardware/media
  unavailable; see USB and microSD below)
- Default LED/network configuration and upstream submission of the split
  patch series

## Standard eMMC layout and sysupgrade

OpenWrt now boots and runs entirely from the internal eMMC; the M.2 SSD is
no longer required and can be removed. Stock eMMC partitions (p1–p7,
including `uImage.bkp`) remain intact, with p7 shrunk to 1 GiB to make room
for the OpenWrt partitions.

- eMMC GPT (`/dev/mmcblk0`, 16 GB):
  - p1 `kernel` (64 MiB ext4) — `/uImage` OpenWrt kernel-only FIT and
    `/uImage.prev`; stock `uImage.bkp` remains untouched
  - p2–p6 — stock `recovery`, `root`, `log`, `data`, `persistent` unchanged
  - p7 `overlay` (1 GiB ext4) — stock UniFi OS overlay preserved for stock
    fallback (originally ~5.6 GiB; shrunk with data preserved)
  - p8 `rootfs` (128 MiB) — raw squashfs OpenWrt rootfs
  - p9 `rootfs_data` (~4.5 GiB ext4) — OpenWrt overlay/config/packages
- Boot: eMMC p1 `/uImage` is a kernel-only FIT (config `udr@1`). U-Boot
  passes `root=/dev/mmcblk0p8 rootfstype=squashfs rootwait`; the kernel mounts
  the squashfs rootfs as `/rom`, and standard OpenWrt `fstools` mounts the
  ext4 `rootfs_data` GPT partition p9 on `/` (`/overlay`).
- The OpenWrt overlay on p9 holds persistent configuration, keys, and
  installed packages; local config/security settings are not part of the
  patch series.
- Sysupgrade image `squashfs-sysupgrade.bin` is a tar with:
  - `kernel` — kernel-only FIT, written atomically to eMMC p1 `/uImage`
    (previous FIT copied to `/uImage.prev`)
  - `root` — squashfs rootfs, written to eMMC p8 (`find_mmc_part rootfs
    mmcblk0`)
  - metadata — fwtool device validation
- `platform.sh` UDR hooks validate tar/board and image magics, write rootfs to
  the eMMC GPT `rootfs` partition, stage/write kernel FIT to eMMC p1, and
  leave p9 `rootfs_data` (config/packages) untouched.
- Verified:
  - boot reports `root=/dev/mmcblk0p8` and mounts `/dev/mmcblk0p9` on
    `/overlay` with existing config preserved
  - SSH `sysupgrade` / LuCI-compatible validation (`sysupgrade -T`) and host
    `scripts/deploy-udr.sh` work end-to-end on the eMMC layout, creating
    `/uImage.prev` and preserving the p9 overlay
  - stock fallback `uImage.bkp` remains bootable with stock partitions
    retained; `fstrim -av` works on the ext4 overlay

## LuCI web interface

- LuCI is built into the OpenWrt rootfs image from the OpenWrt feeds:
  - profile adds `luci` and `px5g-mbedtls`; dependencies include `uhttpd`,
    `rpcd`, `luci-base`, `luci-mod-*`, `luci-app-firewall`,
    `luci-app-package-manager`, and `cgi-io`
- Package files come from the read-only squashfs image; `/overlay` on eMMC
  p9 holds persistent config/security state and packages.
- Online snapshot package feeds (`luci`, `packages`, `routing`, `telephony`)
  are listed in `/etc/apk/repositories.d/customfeeds.list` so `apk add` can
  install additional packages from the matching OpenWrt snapshot. Note that
  `apk upgrade` may pull newer snapshot base packages than the locally built
  image; avoid upgrading base libraries unless intended.
- Verified that the LuCI login page is reachable at the router's LAN address
  and works across sysupgrade/reboot.

## Local configuration notes

The port leaves OpenWrt's default network configuration unchanged (LAN
`192.168.1.1/24`). The tested deployment used a custom LAN subnet, HTTPS for
LuCI, and key-only SSH; these settings live in the persistent `rootfs_data`
overlay and are not part of the patch series or image.

## Front LED ring

The stock U-Boot initializes the HT52241 LED MCU at I2C `0x40` with its
breathing pattern, which previously continued indefinitely because Linux had
no driver for it.

- Added `leds-ht52241.c` (built-in `CONFIG_LEDS_HT52241=y`) and DTS node
  `led-controller@40` (`compatible = "ubnt,ht52241"`, `enable-gpios =
  <&pio 56 GPIO_ACTIVE_HIGH>`, `num-leds = <8>`) with a child `led` node
  (`function = status`, `color = RGB`, `default-color = <0x0000ff>`).
- The driver uses the standard Linux LED **multicolor class** and sends the
  same default-mode RGB I2C commands as U-Boot, toggling the enable GPIO
  around each transaction. It replaces U-Boot's breathing mode with the
  configured default color (steady blue) during probe.
- Exposed as `/sys/class/leds/rgb:status`:
  - `multi_index` = `red green blue`
  - `multi_intensity` = three 0..255 channel values (default `0 0 255`)
  - `brightness` = 0..255 master brightness (default `255`)
  - standard triggers (`none`, `timer`, `heartbeat`, `default-on`,
    `netdev`, etc.) work through the LED class framework
  - optional native MCU breathing/pulsing via `/sys/class/leds/rgb:status/breath`:
    write `0`/`off` for constant color, or `1`..`255` for breathing speed
    (stock U-Boot uses speed `2`); it uses the current RGB intensity and
    brightness, so changing color/brightness updates the pulse; default is
    `breath=0` (steady blue)
  - LuCI System -> LED Configuration lists the LED with colors, brightness,
    and triggers; `system` UCI LED config with `color_red`/`color_green`/
    `color_blue` is applied by `/etc/init.d/led`
- Examples:
  ```sh
  echo "255 0 0" > /sys/class/leds/rgb:status/multi_intensity    # red
  echo "0 255 0" > /sys/class/leds/rgb:status/multi_intensity    # green
  echo "0 0 255" > /sys/class/leds/rgb:status/multi_intensity    # blue
  echo "255 255 255" > /sys/class/leds/rgb:status/multi_intensity # white
  echo 128 > /sys/class/leds/rgb:status/brightness               # dim
  echo timer > /sys/class/leds/rgb:status/trigger                # blink
  echo none > /sys/class/leds/rgb:status/trigger
  echo 2 > /sys/class/leds/rgb:status/breath                     # hardware pulse
  echo off > /sys/class/leds/rgb:status/breath                   # steady color
  ```

## Front display and backlight

The front 0.96" 80x160 ST7735-family LCD is driven by the mainline DRM
`panel-mipi-dbi` driver rather than the stock out-of-tree fbtft driver.

- Display wiring: SPI1 pins 73-76 (`spic1_1`), D/C GPIO77 active-high,
  reset GPIO85 active-high (the mainline MIPI-DBI helper drives logical 1 to
  deassert reset), `spi-max-frequency = <15000000>`, write-only, RGB565.
  `panel-timing` is 80x160 with `hback-porch = <24>` for the ST7735 column
  offset used by the bootloader.
- Firmware: `package/firmware/mipi-dbi/files/ubnt,udr-lcd.txt` is compiled
  into `/lib/firmware/ubnt,udr-lcd.bin` by the new `mipi-dbi-ubnt-udr`
  package. The init sequence is converted from the UDR U-Boot ST7735 setup
  (frame rate, power, VCOM, MADCTL `0x08`, gamma, RGB565, display on).
- Kernel/package support: `kmod-drm-panel-mipi-dbi`, `kmod-backlight-pwm`,
  `mipi-dbi-ubnt-udr`, `video-support`, and a new hidden
  `kmod-drm-client-lib` package for `drm_client_lib.ko`. The mt7622 kernel
  config enables `CONFIG_DRM_FBDEV_EMULATION` plus built-in framebuffer core,
  console, and fonts so `/dev/fb0` and `fbcon` work without the
  target-restricted `kmod-fb` package.
- Backlight: PWM1 channel 0 on pin 95 (`pwm_ch1_2`, group function `pwm`),
  period 4000 ns, `brightness-levels = <0 1 ... 10>`, default level 8. The
  board backlight is active-low, so the DT uses `PWM_POLARITY_INVERTED`.
  `pwm-mediatek` has no polarity bit, so patch
  `979-pwm-mediatek-support-inverted-polarity.patch` emulates inverted
  polarity by inverting the duty cycle; `mt7622.dtsi` `#pwm-cells` is raised
  to 3 to carry the polarity flag.
- Runtime interface:
  ```sh
  echo 0..10 > /sys/class/backlight/backlight/brightness   # 0 off, 10 max
  cat /sys/class/backlight/backlight/brightness
  dd if=pattern.fb of=/dev/fb0 bs=25600 count=1 conv=notrunc
  ```
- Verified in dmesg and visibly: `panel-mipi-dbi` initializes on `spi0.0`,
  registers DRM card0 and `fb0` (`80,160`, stride 160, 16 bpp), fbcon switches
  to 10x20 console, and a 4-quadrant RGB565 pattern displays correctly
  (top-left red, top-right green, bottom-left blue, bottom-right white).
  Backlight brightness 0 turns the backlight off, 8 is bright, and 10 is max.

## Thermal and fan control

The front fan is driven by the LM63 PWM output in hardware automatic fan
control mode (`pwm1_enable = 2`). At boot `/etc/init.d/udr-fan` (START=95)
finds the LM63 hwmon device, switches it to manual mode, sets PWM frequency
(`25000` Hz, readback `25714` Hz) and minimum PWM `80`, programs the lookup
table and 3 °C shared hysteresis, then switches the LM63 back to automatic
mode. No userspace polling loop is needed after setup.

- Programmed LM63 lookup table (temperatures in millidegrees, PWM values):
  - `0 °C` -> `80`; `47 °C` -> `80`
  - `50 °C` -> `140`
  - `60 °C` -> `200`
  - `70 °C` -> `255`
  - `80/100/127 °C` -> `255` (upper table entries kept monotonic)
  - `pwm1_auto_point_temp_hyst = 3000` (3 °C)
- Hardware automatic-mode behavior verified by temporarily shifting the
  writable LM63 `temp2_offset` (restored to 0 afterwards):
  - ~43–49 °C: PWM `73` readback (~1.1k RPM)
  - rising across ~50 °C -> PWM `146` (~3.3k RPM)
  - rising across ~60 °C -> PWM `200` (~4.5k RPM)
  - rising across ~70–71 °C -> PWM `255` (~6.0k RPM)
  - step-down thresholds verified with 3 °C hysteresis: `255 -> 200` below
    67 °C, `200 -> 140` below 57 °C, `140 -> 80` below 47 °C
  - offset restored to 0 -> returned to PWM `73` / ~1.1k RPM
- Measured PWM-to-RPM response (manual-mode characterization): PWM `0`/`40`
  -> fan stops; `80` -> ~1.07k RPM; `140` -> ~3.3k RPM; `200` -> ~4.5k RPM;
  `255` -> ~6.0k RPM.
- CPU load test (both Cortex-A53 cores at 100% for 2-3 minutes, load average
  ~1.9): CPU thermal rose from ~45 °C to ~52-54 °C, LM63 `temp1` stayed
  ~39-43 °C and `temp2` rose from ~40.5 °C to ~43.5 °C. Since `temp2` stayed
  well below the 50 °C step, the fan correctly remained at its ~1.1k RPM
  minimum; no thermal alarms or critical trips occurred. The 10-minute 1 GbE
  soak later held CPU 48.3–52.1 °C with fan 1083–1088 RPM and no thermal
  alarms.
- Runtime diagnostics:
  ```sh
  sensors
  cat /sys/class/hwmon/hwmon1/temp1_input /sys/class/hwmon/hwmon1/temp2_input
  cat /sys/class/hwmon/hwmon1/pwm1_enable /sys/class/hwmon/hwmon1/pwm1
  cat /sys/class/hwmon/hwmon1/fan1_input
  ```

## USB and microSD

### USB host and internal CM102S audio

- The MT7622 xHCI host (`xhci-mtk`) registers USB bus 1 (USB 2.0) and bus 2
  (USB 3.0 SuperSpeed). No external USB ports are exposed on the UDR, so the
  internal CM102-A+/102S+ audio device is the only attached USB device.
- Device `1-1` is `0d8c:0103` C-Media `USB Sound Device` (full speed, 12 Mbps)
  with audio-control and audio-streaming interfaces. With `kmod-usb-audio`,
  `kmod-sound-core`, `kmod-media-controller`, `audio-support` and
  `alsa-utils` included:
  - dmesg reports `usb 1-1: set volume quirk for CM102-A+/102S+` and binds
    both interfaces to `snd-usb-audio`
  - ALSA card 0 is `MicroII [Audio Advantage MicroII]` with
    `/dev/snd/pcmC0D0p` and mixer controls `PCM Playback Volume/Switch`,
    `Loudness`, and IEC958 controls
  - `aplay -D hw:0,0` successfully played 440 Hz stereo S16_LE WAV files at
    48000 Hz and 44100 Hz; `/proc/asound/card0/stream0` reports the expected
    S16_LE stereo 44.1/48 kHz playback format
- USB mass-storage and filesystem support are built into the image profile:
  `kmod-usb-storage`, `kmod-usb-storage-uas`, `kmod-fs-vfat`,
  `kmod-fs-exfat` (SCSI core and `sd` are built in for the SATA SSD and USB
  storage). The
  `usb_storage`, `uas`, `vfat`, `fat` and `exfat` modules load successfully.
- **Limitation:** the UDR has no exposed USB ports, so external USB storage
  end-to-end enumeration and read/write validation remain untested. The xHCI
  host path itself is verified by the internal full-speed audio device.

### microSD

- `mmc1` (`mtk-msdc 11240000.mmc`) probes with `Got CD GPIO`; the card-detect
  line is GPIO52 with pinctrl bias pull-up.
- The vendor DTS specifies `cd-gpios = <&pio 52 0>` (active-high), and the
  socket pulls CD low when empty (measured `lo` with pull-up) and opens/pulls
  high when a card is inserted. The mainline DTS was corrected to
  `cd-gpios = <&pio 52 GPIO_ACTIVE_HIGH>`.
- **Limitation:** microSD media validation is pending; card insertion
  detection, enumeration, mount, and read/write tests have not been verified.
  The controller, pinmux, pull-up, and active-high card-detect IRQ are
  configured and the host is ready for a card.

## PoE controller (BCM59121)

- Hardware: a Nuvoton M05xx LAN MCU fronting a Broadcom BCM59121 at I2C0
  address `0x20`, reset on GPIO68. The hardware reset is **active-high**
  (physical low releases the MCU and physical high holds it in reset); the
  mainline DTS therefore uses `reset-gpios = <&pio 68 GPIO_ACTIVE_HIGH>`.
  The vendor IRQ GPIO70 is not used.
- Ports: UDR has two PoE ports, LAN3 and LAN4, wired as 2-pair 802.3af
  (Pair B: 4,5+ / 7,8-), rated 15.4 W per port with a 40 W total budget.
  LAN3 is switch port 2 and maps to PSE MCU port 1 (`pse_pi1`); LAN4 is
  switch port 3 and maps to MCU port 0 (`pse_pi0`).
- Protocol: the MCU answers the Realtek/Broadcom Gen1 dialect, but requires
  raw I2C framing for reads. Using the SMBus read framing (leading command
  byte) returns the Gen1 INCOMPLETE response (`0xfd`); raw 12-byte write/read
  frames work and report `BCM59121` ID `0xe121` with two ports.
- Driver / DTS integration:
  - `816-01`..`816-03`, `817-01`..`817-04`, `899-*` port the PSE MCU core,
    I2C/UART transports and fixes from `target/linux/realtek` to mediatek.
  - `818-net-pse-pd-realtek-pse-mcu-add-raw-i2c-gen1.patch` adds the
    `realtek,pse-mcu-gen1-i2c` raw-I2C Gen1 compatible.
  - `905-net-pse-pd-realtek-pse-mcu-add-ubnt-udr-variant.patch` adds the
    `ubnt,udr-poe` board match data with a 15.4 W per-port cap, programs the
    per-port limits into the MCU during probe, and clamps the advertised
    power-limit range to 15400 mW.
  - The DTS has an `ethernet-pse@20` node with `pse-pis` for ports 0/1 and
    `vmain-supply = <&reg_poe_54v>` (fixed 54 V regulator with
    `regulator-power-budget-milliwatt = <40000>`), which makes the driver
    configure the MCU global budget.
  - The MT7531 switch now describes its internal PHYs in an `mdio` child
    node and uses `phy-handle` on all user ports; `pses` links attach
    `lan3` to `pse_pi1` and `lan4` to `pse_pi0`. PHY link IRQs are polled.
  - Image packages: `kmod-pse-realtek-mcu-i2c` and `ethtool-full`
    (`--show-pse`/`--set-pse` require netlink support).
- Validated:
  - Probe logs `Nuvoton M05xx LAN MCU, BCM59121 (id 0xe121), 2 ports across
    1 PSE chip(s)`; `pse-0-0020_pi0`/`pse-0-0020_pi1` regulators register.
  - The `poe-54v` regulator reports `power_budget_milliwatt=40000` and
    `power_requested_milliwatt=40000`, confirming the global budget was
    applied to the MCU.
  - `ethtool --show-pse lan3` and `lan4` report admin enabled, available
    power limit 15400, range max 15400, priority max 3; `lan1`/`lan2`/`wan`
    report no PSE attached.
  - Admin enable/disable works independently per port; priority set/read
    works; limit writes round up to the MCU's 200 mW LSB (12300 -> 12400) and
    values above 15400 are rejected (`ERANGE`); restoring 15400 works.
  - Cold-reset test: unbinding the driver, asserting/deasserting GPIO68,
    verifying MCU defaults (port limit raw 0, global budget 400 = 40 W) and
    rebinding reprograms both ports to 15400 mW and re-applies the 40 W
    global budget.
  - Per-port `detection_legacy` sysfs attributes (from `899-*`) are readable
    and writable.
  - Actual PD load test (a PoE device connected to LAN4): the PD received
    power and `ethtool --show-pse lan4` reported `delivering power` with
    `Clause 33 PSE Actual Power: 2500-2600` mW and the Ethernet link came up
    at 100 Mb/s full duplex. Disabling `lan3` left `lan4` powered (~2500 mW,
    link up). Disabling `lan4` powered the PD down (admin disabled, actual
    power attribute gone, link down); re-enabling `lan4` restored power
    (1.9 W during boot, then 2.6 W) and the 100 Mb/s link returned.
- Runtime commands:
  ```sh
  ethtool --show-pse lan3
  ethtool --show-pse lan4
  ethtool --set-pse lan3 c33-pse-admin-control disable
  ethtool --set-pse lan3 c33-pse-admin-control enable
  ethtool --set-pse lan3 c33-pse-avail-pw-limit 15400
  ethtool --set-pse lan3 prio 0..3
  cat /sys/devices/platform/11007000.i2c/i2c-0/0-0020/port0/detection_legacy
  ```
- **Limitations:** PD detection/power delivery was verified with a connected
  PoE device on LAN4, but not with a full 15.4 W load. An empty port (lan3)
  still reports `delivering power` status from the MCU even with no PD
  attached, although the `Actual Power` attribute is absent; the status
  text alone is not proof of a powered PD. The UDR board is 2-pair 802.3af
  only; the driver intentionally caps each port at 15.4 W (even though the
  BCM59121 silicon supports higher power). PoE+ or PoE++ operation is not
  supported or rated on this board.

## Bluetooth (UART3 / MT7915 serdev)

- Hardware path: the UDR uses the **MT7915 Bluetooth controller on UART3**
  (not the MT7622 BTIF), wired to pins 79/80 (RTS3/CTS3) and 81/82
  (TXD3/RXD3). The vendor U-Boot default environment runs `mtk_ble_adv` on
  every boot, which powers/resets the MT7915 over GPIO61/`0x1a143510` and
  sends WMT power-on + HCI reset over UART3 at 115200 baud.
- Kernel driver:
  - `915-bluetooth-btmtkuart-add-mt7915-bluetooth.patch` adds the
    `mediatek,mt7915-bluetooth` match to `btmtkuart` using standalone
    hardware sequencing and hardware RTS/CTS flow control at 921600 baud,
    with `mediatek/mt7915dan-bt.bin` as the firmware name.
  - The DTS moves UART3 pin control to the serdev `bluetooth` child
    (`pinctrl-names = "default", "runtime"`, both `uart3_pins`), sets
    `current-speed = <921600>`, and leaves the parent UART without a
    conflicting pinctrl state.
  - The UDR profile includes `kmod-btmtkuart` (pulling `kmod-bluetooth`,
    `kmod-btmtk`, `kmod-hci-uart` and `mt7622bt-firmware`) and
    `bluez-utils` (`hciconfig`, `hcitool`). The controller reports
    `Firmware already downloaded` from the bootloader, so no separate
    MT7915 firmware file is needed.
- Validated:
  - dmesg reports `btmtkuart serial0-0: supply vcc not found, using dummy
    regulator`, `Bluetooth: hci0: Firmware already downloaded`, and
    `Bluetooth: hci0: Device setup in 173586 usecs`.
  - `hciconfig -a` exposes `hci0` as `Type: Primary Bus: UART` with a generic
    default BD address, features, packet types and `DOWN` state.
  - `hciconfig hci0 up` transitions to `UP RUNNING`; `hcitool dev` lists
    `hci0`; `hcitool -i hci0 lescan --duplicates` discovers nearby BLE
    devices with no HCI errors.
  - An HCI down/up cycle succeeds and re-runs setup (`Device setup in
    40269 usecs`).
  - MT7622 2.4 GHz WMAC and MT7915 5 GHz Wi-Fi still initialize and
    `wl0-ap0`/`wl1-ap0` remain up alongside Bluetooth.
- Runtime commands:
  ```sh
  hciconfig -a
  hciconfig hci0 up
  hcitool dev
  hcitool -i hci0 lescan --duplicates
  ```
- **Limitations:** the controller reports a generic default BD address
  rather than a per-board EEPROM MAC; changing it requires BlueZ/`btmgmt` or
  a board MAC provisioning mechanism. BLE
  advertising/GATT and BR/EDR pairing were not separately exercised;
  HCI setup and LE scanning are verified. `bluez-utils` is included for
  `hciconfig`/`hcitool`; `bluez-daemon`/`bluetoothctl` are not included in
  the default image.

## Performance, stability, timekeeping, and storage health

Validation used `iperf3` on the router and a Linux host connected directly to
LAN1; wireless tests used a dedicated station interface on the test host to
avoid shared-radio interference.

- **Wired Ethernet (LAN1, 1 Gbps full duplex):**
  - single TCP stream: 942 Mbit/s host->router (939 Mbit/s received) and
    939 Mbit/s router->host (938 Mbit/s received)
  - 4 TCP streams: 948 Mbit/s host->router (941 Mbit/s received) and
    920 Mbit/s router->host (917 Mbit/s received)
  - zero TCP retransmits; `lan1`/`eth0` RX and TX error counters remained 0
- **Wi-Fi 5 GHz (channel 100/5500 MHz, 160 MHz BSS; station
  associated at HE 2x2 80 MHz MCS11, 1200.9 Mbit/s PHY):**
  - ping: 20/20 replies, 0% loss, avg 5.4 ms (min 1.0 / max 7.5 ms)
  - single TCP stream: 988 Mbit/s host->router and 842 Mbit/s router->host
  - 4 TCP streams: 965 Mbit/s host->router and 898 Mbit/s router->host
  - zero TCP retransmits
- **Wi-Fi 2.4 GHz (channel 1/2412 MHz, 20 MHz HT; station
  associated at MCS15 short GI, 144.4 Mbit/s PHY):**
  - ping: 20/20 replies, 0% loss, avg 6.6 ms (min 0.8 / max 36.9 ms)
  - single TCP stream: 72 Mbit/s host->router (69 Mbit/s received) and
    80 Mbit/s router->host (78 Mbit/s received)
  - 4 TCP streams: 73 Mbit/s host->router (69 Mbit/s received) and
    84 Mbit/s router->host (80 Mbit/s received)
  - zero TCP retransmits and zero RX drops; AP/station both stayed at MCS15
- **Long-term stability:** a 10-minute full-duplex 1 GbE soak
  (`iperf3 -P 2 --bidir -t 600`) with 1 Hz ping completed with 938 Mbit/s
  host->router and 915 Mbit/s router->host (0 TCP retransmits), 600/600 ping
  replies (0% loss, avg 5.17 ms, max 8.11 ms), zero LAN1 RX/TX errors, and no
  new kernel errors or resets. CPU thermal stayed at 48.3–52.1 °C, LM63
  `temp1` 42–44 °C / `temp2` 42.6–44.5 °C, fan steady at 1083–1088 RPM
  (PWM 73), and load peaked at 1.84 on the dual-core CPU.
- **RTC / NTP:**
  - the external S35390A registers as `rtc0` (`rtc-s35390a 0-0030`) and the
    kernel sets the system clock from it on every boot.
  - writing the system clock back to the RTC with `hwclock -w -u -f /dev/rtc0`
    worked and the RTC epoch tracked the system time; after a reboot the RTC
    restored that saved time before NTP started, confirming the backup battery
    and RTC write path.
  - the OpenWrt `sysntpd` service runs BusyBox `ntpd` with the pool.ntp.org
    servers. NTP sync was verified by setting the router clock 1 hour and then
    10 minutes behind and restarting `sysntpd`: the clock stepped back to
    current UTC within 2-4 seconds, and `/var/state/dnsmasqsec` records
    `ntpd says time is valid`.
  - `sysfixtime` saves system time to the RTC on shutdown and restores it at
    boot; the UDR profile includes `kmod-rtc-s35390a` for the `rtc-s35390a`
    driver.
- **Storage health / TRIM:**
  - `smartctl 7.5` / `smartmontools` and `fstrim` are included in the UDR
    image profile.
  - With the M.2 SSD installed, `smartctl -a /dev/sda` identified the
    Kingston `OM4P0S3128B-A0` (128 GB, SATA 3.0 Gb/s), reported SMART health
    `PASSED`, and confirmed `TRIM Command: Available`; a short offline
    self-test completed without error.
  - `fstrim -av` succeeds on both the SSD ext4 overlay and the eMMC
    `rootfs_data` overlay (`/dev/mmcblk0p9`). The SSD is optional and can be
    removed.

Runtime diagnostics:

```sh
ethtool lan1 | grep -E 'Speed|Duplex|Link detected'
iperf3 -c <router-ip> -t 10           # or -R / -P 4 / --bidir
iw dev wl1-ap0 station dump
smartctl -H -A /dev/sda
smartctl -l selftest /dev/sda        # smartctl -t short /dev/sda to run one
fstrim -av
hwclock -w -u -f /dev/rtc0
date -u; cat /sys/class/rtc/rtc0/since_epoch
```

## Recovery overview

See `docs/installation.md` for recovery and restore procedures. Keep local
backups of the original NOR partitions (especially `u-boot`), the eMMC GPT,
the stock eMMC partitions, and the stock `uImage`/`uImage.bkp` before
flashing.
