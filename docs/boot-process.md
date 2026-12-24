# UDR boot process and storage layout

Analyzed from `bootlog.0` and `ubootmenu.0` against the UDR U-Boot GPL source.

## Boot chain

1. Boot ROM loads the MediaTek preloader from NOR.
   - Preloader build time: `20200911-110210`.
   - SoC: MT7622A, CPU 1.35 GHz, DRAM 1.6 GHz.
   - Initial partition view: `PRELOADER` (`0x0`..`0x3ffff`), `tee1`
     (`0x40000`..`0x5ffff`), `lk` (`0x60000`..`0x9ffff` minimum).
2. Preloader loads ATF (`tee1`) from `0x40000` and U-Boot (`lk`) from
   `0x60000` using MediaTek image headers, then jumps to ATF/U-Boot.
3. U-Boot starts (build date `Feb 08 2023 - 14:51:39`).
   - Stored environment fails CRC: `*** Warning - bad CRC, using default
     environment`.
   - Boot delay: 1 second (`Hit any key to stop autoboot: 1`).
4. U-Boot runs `bootcmd = run emmcdualfit`:
   - `mtk_ble_adv`
   - `mmc device 0; mmc init`
   - `run bootkernel` -> `ext4load mmc 0:1 $loadaddr uImage; bootm $fitbootconf`
   - fallback `run bootkernelbkp` -> same with `uImage.bkp`
   - fallback `run emmcdualfitrecovery` -> raw read at LBA `0x20800` for
     `0xffff` blocks and `bootm`
5. FIT configuration `udr@1` at `0x4007ff28` is loaded and signature-verified.
6. Kernel command line: `root=rootfs console=ttyS0,115200 panic=3 leds_mcu=ht52241`.
7. Initramfs mounts the Debian-based UniFi OS rootfs from eMMC and starts
   systemd.

## U-Boot environment (default built-in env)

```text
bootcmd=run emmcdualfit
bootdelay=1
bootfile=uImage
loadaddr=0x4007FF28
loadaddr_payload=0x4007FF28
fitbootconf=0x4007FF28#udr@1
bootargsemmcdual0=run rootargsemmcdual0; setenv bootargs $rootargs console=ttyS0,115200 panic=3 leds_mcu=$leds_mcu $bootargsextra; printenv bootargs
bootkernel=run bootargsemmcdual0; ext4load mmc 0:1 $loadaddr uImage; bootm $fitbootconf
bootkernelbkp=setenv img_suffix .bkp; run bootargsemmcdual0; ext4load mmc 0:1 $loadaddr uImage$img_suffix; bootm $fitbootconf
boottftp=download_setting kernel; mmc init; run bootargsemmcdual0; tftpboot ${loadaddr} ${kernel_filename}; bootm
bootupd=download_setting uboot; tftpboot ${loadaddr} ${uboot_filename}; run wr_uboot; invaild_env
bootupdb=loadb; run wr_uboot; invaild_env
emmcdualfit=mtk_ble_adv;mmc device 0;mmc init;run bootkernel; run bootkernelbkp;run emmcdualfitrecovery;
emmcdualfitrecovery=mtk_ble_adv;mmc device 0;mmc init;mmc read $loadaddr 0x00020800 0xffff;run bootargsrecovery;bootm $fitbootconf
wr_uboot=filesize_check 0x160000;if test ${filesize_result} = good; then snor erase 0x60000 0x160000;snor write ${loadaddr} 0x60000 0x160000;fi
leds_mcu=ht52241
uboot_filename=u-boot-mtk.bin
serverip=192.168.1.1
ipaddr=192.168.1.30
ethaddr=02:00:00:00:00:01
```

`bootargsrecovery=setenv bootargs console=ttyS0,115200 boot=recovery leds_mcu=$leds_mcu`.

## U-Boot commands available

`help` lists, among others:

- `mmc` / `mmc2` / `mmcinfo` — init, device, read, write
- `nor` / `snor` — SPI NOR operations
- `ext4load`, `ext4ls`, `fatload`, `fatls`, `fatinfo`
- `tftpboot`, `bootp`, `ping`
- `loadb`, `loadx`, `loady`
- `bootm`, `go`, `boot`, `bootd`, `bootubnt`
- `fdt`, `i2c`, `mdio`, `reg`, `gpt`, `part`, `env`, `setenv`, `saveenv`

There is no `booti` or `bootz`.

## FIT image and signature

`ext4ls mmc 0:1 /` shows:

```text
uImage      17329530
uImage.bkp  17328946
```

Boot log shows the FIT configuration `udr@1` contains:

- `kernel@1`: gzip kernel, load/entry `0x43080000`, ~4.7 MiB
- `ramdisk@1`: gzip ramdisk, ~11.8 MiB
- `fdt@1`: `mt7622-ubnt-udr` devicetree, ~33.3 KiB

Each component carries:

```text
Sign algo: sha1,rsa2048:udr_mt7622
```

U-Boot GPL source confirms `CONFIG_FIT_SIGNATURE` is enabled, and the
`udr_mt7622` key node in U-Boot's own DTB has `required = "image"`. The source
in `common/image-sig.c` iterates all keys with `required = "image"` and calls
`fit_image_verify_sig()` for each, so an unsigned FIT image will fail
verification.

### Implication

A standard unsigned OpenWrt FIT image will not boot under stock U-Boot. The
practical path is a U-Boot mod (similar to OpenWrt's UniFi 6 LR `ubootmod`
targets) or another custom bootloader chain.

## eMMC GPT layout

Confirmed by U-Boot and Linux (`mmcblk0`, 16 GB eMMC):

| Part | Label | Start LBA | End LBA | Size |
| ---: | --- | ---: | ---: | ---: |
| 1 | kernel | `0x00000800` | `0x000207ff` | 64 MiB |
| 2 | recovery | `0x00020800` | `0x000307ff` | 32 MiB |
| 3 | root | `0x00030800` | `0x004307ff` | 2 GiB |
| 4 | log | `0x00430800` | `0x006307ff` | 1 GiB |
| 5 | data | `0x00630800` | `0x00e307ff` | 4 GiB |
| 6 | persistent | `0x00e30800` | `0x012307ff` | 2 GiB |
| 7 | overlay | `0x01230800` | `0x01d597ff` | ~5.7 GiB |

Additional eMMC hardware partitions exist: `mmcblk0boot0`, `mmcblk0boot1`,
`mmcblk0rpmb` (4 MiB each).

Partition 1 (`kernel`) is ext4 and contains `uImage` and `uImage.bkp`.
Partition 2 (`recovery`) is read raw by U-Boot at LBA `0x20800`.

## Stock firmware observations

- UniFi OS version in log: `UDR.mt7622.v6.0.19.7ffc2e2.261119.2229`.
- Root filesystem is Debian GNU/Linux 13 (trixie) with systemd, mounted via
  initramfs; kernel is MediaTek vendor 4.4.198-ui-mtk.
- M.2 SATA SSD `/dev/sda` is a 128 GB Kingston OM4P0S3128B-A0 with partitions
  `sda1`, `sda2` (swap), `sda5`. The OpenWrt port now runs entirely from eMMC
  (p1 kernel FIT, p8 rootfs, p9 rootfs_data), so this SSD is optional and can
  be removed.
- Boot log shows PoE controller `udx_poe_bcm 0-0020` initially fails to get
  power management status (`Bad resp type...`) under stock firmware. The
  device is a Nuvoton M05xx LAN MCU fronting a BCM59121 at I2C `0x20`; under
  OpenWrt it is supported via the Gen1 raw-I2C PSE MCU driver (see
  `openwrt-port.md`).
- Stock firmware also loads a Bluetooth controller over UART3 (`btmtk_info`
  logs, `hci_register_dev`); the controller is the MT7915 Bluetooth subsystem
  and U-Boot powers/resets it via `mtk_ble_adv` before booting Linux. OpenWrt
  uses the mainline `btmtkuart` serdev driver (also see `openwrt-port.md`).
- Front display `st7735fb` registers `fb0`, using 25600 KiB video memory,
  `rst_gpio=494`, `dc_gpio=486`.
