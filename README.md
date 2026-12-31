# HT-HC01P v2 (MM6108) SPI bring-up failure repro + fix

Repro package for a Morse Micro **MM6108 / HT-HC01P v2** Wi-Fi HaLow module
failing to probe over SPI on a **Radxa Cubie A7A (Allwinner sun60iw2)** with
the stock `morse_driver` SPI timing.

## Problem

During probe/firmware download the driver fails with:

```
MORSE SPI ACK DEBUG: first=0xff current=unexpected response
morse_spi_cmd53_write failed
spi: cmd53_write ... (ret:-71)
morse_firmware_prepare failed: -5
morse_spi_probe: probe failed (ret:-5)
```

The MM6108 accepts the CMD53 command (R1 OK) but the host never sees a valid
SDIO-SPI data-response token for the write data block within the clock window.
The bus then desyncs (`first=0x00` on following writes).

## Quick workaround (no rebuild)

```sh
sudo modprobe -r morse
sudo modprobe morse bcf=bcf_HC01P-V2.bin enable_ext_xtal_init=1 spi_clock_speed=1000000 \
  spi_post_write_status_bytes=64 spi_inter_block_delay_bytes=64
sleep 6
dmesg | tail -80
iw dev
```

This made the device probe successfully on the affected board (`wlan1` / phy6).

## Patch

`patches/0001-spi-increase-cmd53-write-data-response-window.patch`

- raises `spi_post_write_status_bytes` default from `4` to `16`
- uses `max(spi_post_write_status_bytes, mspi->inter_block_delay_bytes)` for
  byte-mode CMD53 writes

> Note: the patched default (16) was **not enough** on this specific target; 64
> was required. The patch is the right direction; the default may need to be
> larger for MM610x/ext-xtal GPIO-SPI setups.

## Reproduce

See [`docs/repro-steps.md`](docs/repro-steps.md). **This board boots via UEFI**
(the DTB comes from UEFI, not radxa overlays) — see [`docs/dtb-uefi.md`](docs/dtb-uefi.md)
for the required `board.dtb` SPI1/MM6108 node (orig vs live DTB and diff included).

```sh
sudo ./scripts/reproduce.sh broken   # reproduce
sudo ./scripts/reproduce.sh fixed    # workaround
sudo ./scripts/reproduce.sh collect  # collect logs
```

## Build / apply

```sh
sudo ./scripts/apply-fix-build-install.sh /usr/src/morse_driver
```

Or manually:

```sh
cd /usr/src/morse_driver
git apply /path/to/patches/0001-spi-increase-cmd53-write-data-response-window.patch
./build.sh
sudo cp morse.ko /lib/modules/$(uname -r)/extra/morse.ko
sudo depmod -a
```

## Package contents

```
.
├── README.md
├── LICENSE
├── conf/
│   ├── morse.conf.broken          # original modprobe config
│   └── morse.conf.working         # working config (64/64 timing)
├── docs/
│   ├── analysis.md                # root-cause analysis
│   ├── dtb-uefi.md                # UEFI board DTB notes + required node
│   ├── repro-steps.md             # reproduction steps
│   └── environment.txt            # captured environment
├── dts/
│   ├── board.dtb.orig             # original board DTB (before Morse node)
│   ├── board.dtb.orig.dts
│   ├── board-live.dtb             # live DTB captured from /sys/firmware/fdt
│   ├── board-live.dts
│   └── board-morse-spi1.diff      # orig -> live diff (the required DT change)
├── logs/
│   ├── dmesg-failure-default-window.log
│   └── dmesg-success-64byte-window.log
├── patches/
│   └── 0001-spi-increase-cmd53-write-data-response-window.patch
└── scripts/
    ├── apply-fix-build-install.sh
    ├── build-morse.sh             # copy of working build.sh
    └── reproduce.sh
```

## Environment (captured)

- Board: Radxa Cubie A7A, Allwinner sun60iw2
- Kernel: `7.4.0-sun60iw2` aarch64 (UEFI boot)
- SPI: `2541000.spi` / `spi1.0`, `morsemicro,mm6108-spi`
- Module: Heltec HT-HC01P v2 (MM6108IQ), SPI
- Driver: Morse Micro morse_driver `0-rel_mm6108_2_3_0_2026_Nov_08` (`ed925e2`)
- BCF: `bcf_HC01P-V2.bin`

## Upstream refs

- https://github.com/MorseMicro/morse_driver
- https://heltec.org/project/hc01p-v2
