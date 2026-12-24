# UDR hardware notes

Sources: PCB photos (`board1.png`, `board2.png`), vendor GPL DTS
(`ubnt-udr.dts`), stock boot log (`bootlog.0`), U-Boot GPL source, and the
public UDR teardown.

## Core components

| Component | Details |
| --- | --- |
| SoC | MediaTek MT7622A, 2x Cortex-A53 @ 1.35 GHz |
| RAM | 2 GB (kernel reports ~2 GB available; U-Boot DRAM init 2 GiB) |
| PMIC | MT6380 |
| NOR flash | Macronix MX25L6405D, 8 MB (8192 KiB) |
| eMMC | 16 GB HS200 (`mmc0`, 14.7 GiB usable); OpenWrt uses p1 kernel FIT, p8 `rootfs` squashfs, p9 `rootfs_data` overlay; p7 stock overlay preserved at 1 GiB |
| Switch | MediaTek MT7531AE rev 1 |
| Wi-Fi | MT7622 built-in WMAC + MT7915 on PCIe0 (vendor drivers expose `ra0`, `rai0`) |
| Bluetooth | MT7915 Bluetooth over UART3 (pins 79–82: RTS3/CTS3/TXD3/RXD3); serdev `btmtkuart`, U-Boot `mtk_ble_adv` powers/resets controller |
| SATA SSD | M.2 SATA, Kingston OM4P0S3128B-A0, 128 GB (`/dev/sda`); optional, no longer used by OpenWrt and can be removed |
| USB | Internal xHCI bus only (no exposed USB ports); CM102S USB audio at `1-1` (`0d8c:0103`) |
| microSD | `mmc1` / SD slot, card detect GPIO52 active-high (low when empty, pull-up) |
| RTC | S35390A at I2C address `0x30` |
| Fan/temp sensor | LM63 at I2C address `0x4c` (per vendor DTS) |
| PoE controller | Nuvoton M05xx LAN MCU + BCM59121 at I2C `0x20`, reset GPIO68 active-high (low releases); LAN3/LAN4 PoE (MCU ports 1/0), 802.3af 15.4 W/port, 40 W budget |
| LED controllers | HT32F52241 at `0x40`, `thunder_grb` at `0x38` |
| Display | ST7735 on SPI1, 0.96" front LCD |
| Audio | CM102S USB audio (internal full-speed USB device, ALSA card 0 playback) |

## Ethernet / switch

Vendor DTS describes a DSA layout with MT7531 switch:

- External ports `eth0`..`eth4` using internal GPHYs 0..4.
- Port map string `llllw` = 4 LAN + 1 WAN.
- CPU port 6, SGMII fixed link.
- Additional `deprecated` and `ppd` ports are present in vendor DT.

Boot log confirms `MT7531AE rev 1`, DSA probing, and PHY addresses 0..4.

- PoE is available on LAN3 (switch port 2 -> PSE MCU port 1) and LAN4
  (switch port 3 -> PSE MCU port 0). UDR uses only Pair B (pins 4,5 / 7,8,
  2-pair) at 802.3af 15.4 W per port with a 40 W total PoE budget; the
  BCM59121 controller itself supports higher power, but the UDR board is
  wired/rated for 802.3af only.

## Wi-Fi

- `pcie0` link comes up; PCIe device reports as MT7915.
- Vendor kernel loads MT7915 (`rai0`) and built-in MT7622 Wi-Fi (`ra0`).
- The MT7915 also provides the board's Bluetooth controller over UART3
  (pins 79–82, hardware RTS/CTS). U-Boot's default environment runs
  `mtk_ble_adv` before booting Linux; OpenWrt attaches it through the
  `mediatek,mt7915-bluetooth` serdev node and `btmtkuart`.
- Boot log notes `Use 1st /etc_ro/wlan/MT7622_EEPROM.bin default bin.`
- The `Factory` and `EEPROM` NOR partitions contain MAC address and radio
  calibration data.

## Serial console header

Location: `board2.png` (back/bottom side with RJ45 cutouts and upside-down
Ubiquiti logo), right edge near the ruler, **below the large mounting hole**,
roughly x≈1160, y≈635–720 in the 1338×1006 image.

It is a single vertical row of 4 unpopulated pads in a white rounded-rectangle
silkscreen.

Pin order from the square pad downward (in `board2.png` orientation):

1. **3.3 V** (square pad)
2. **RX**
3. **TX** (data out of UDR)
4. **GND**

Serial settings: **115200 8N1**, 3.3 V TTL levels.

Wiring a 3.3 V USB-TTL adapter:

- Adapter TX -> UDR RX (pin 2)
- Adapter RX -> UDR TX (pin 3)
- Adapter GND -> UDR GND (pin 4)
- Leave adapter VCC/3.3 V disconnected

Note: `board1.png` near the top-right edge and `board2.png` near the
`U132`-style chip both have 2×4 unpopulated headers; those are 8-pin headers
and are **not** the serial console.

## Power and fan connectors

The main board has two 4-pin power inputs from the internal PSU and a separate
4-pin fan connector:

- **Fan:** white 4-pin connector at the bottom-left corner of the main board
  (`board1.png`), next to the four bare unpopulated pads. Harness has four thin
  black wires. Controlled by the LM63 fan controller (I2C `0x4c`).
- **22 V main power (`J4`):** white 4-pin connector slightly right of the fan
  connector, near the `22V` silkscreen. Harness has red/white/blue/black wires.
- **54 V PoE power (`PSE 54V`):** white 4-pin connector higher up along the
  left board edge, near the `PSE 54V` silkscreen. Harness has
  red/white/blue/black wires.

The fan and 54 V connectors use the same 4-pin JST style and can physically be
swapped. Doing so results in a non-spinning fan and cold power resets shortly
after boot; it may also damage the fan or LM63 fan-control circuit.

## NOR partition layout

Confirmed by the kernel boot log (`mtk_nor`, 8 MB MX25L6405D):

| MTD | Offset | Size | Label |
| --- | ---: | ---: | --- |
| mtd0 | `0x000000` | `0x040000` (256 KiB) | Preloader |
| mtd1 | `0x040000` | `0x020000` (128 KiB) | ATF |
| mtd2 | `0x060000` | `0x160000` (1.375 MiB) | u-boot |
| mtd3 | `0x1c0000` | `0x010000` (64 KiB) | u-boot-env |
| mtd4 | `0x1d0000` | `0x010000` (64 KiB) | u-boot-env-2 |
| mtd5 | `0x1e0000` | `0x040000` (256 KiB) | Factory |
| mtd6 | `0x220000` | `0x010000` (64 KiB) | EEPROM |
| mtd7 | `0x230000` | `0x5d0000` (5.8125 MiB) | config |

## Board identifiers

U-Boot reports:

```text
board=mt7622_evb
board_name=mt7622_evb
board_id=udr
soc=mt7622
subsystem id: 0xeccc
hardware revision id: 0x00031217
```
