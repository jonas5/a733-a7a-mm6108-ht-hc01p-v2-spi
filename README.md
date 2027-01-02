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

## A7A 40-pin GPIO wiring

Verified against `dts/board-live.dts` (`gpio-line-names` on `&pio` `0x4a` / `&r_pio` `0x47` and the live `mm6108@0` node):

| Signal | A7A GPIO | Physical pin | Function |
|---|---|---|---|
| SPI MOSI | `PD12` | 19 | Data A7A → MM6108 |
| SPI MISO | `PD13` | 21 | Data MM6108 → A7A |
| SPI CLK | `PD11` | 23 | SPI clock |
| SPI CS0 | `PD10` | 24 | Chip select |
| RESET | `PK5` | 29 | Radio reset |
| IRQ | `PL10` | 22 | Radio interrupt |
| WAKE / Power control 1 | `PJ22` | 5 | GPIO control |
| BUSY / Power control 2 | `PD14` | 26 | GPIO control |
| 3.3V | `3.3V` | 1 or 17 | Power |
| GND | `GND` | 6, 9, 14, 20, 25, 30, 34 or 39 | Ground |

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

---

## Where to Buy Allwinner A733 Hardware

*As an Amazon Associate and AliExpress affiliate, I earn from qualifying purchases. Links below help support continued open-source Allwinner A733 Linux development at no extra cost to you.*

| Board / Variant | Amazon UK | AliExpress |
|---|---|---|
| **Heltec HT-HC01P V2** Mini PCIe Wi-Fi HaLow | — | [View on AliExpress](https://s.click.aliexpress.com/e/_c4lC1vDK) |
| **Radxa Cubie A7S** (4GB / 6GB / 8GB) | — | [View on AliExpress](https://s.click.aliexpress.com/e/_c3uP6BX7) |
| **Radxa Cubie A7A** 4GB LPDDR5 (Edge AI Platform) | [View on Amazon UK](https://link.amazon/B0i32QyPh) | [Option 1](https://s.click.aliexpress.com/e/_c4p8ZPoV) / [Option 2](https://s.click.aliexpress.com/e/_c4dHlGBn) |
| **Radxa Cubie A7A** 6GB LPDDR5 (Edge AI Platform) | [View on Amazon UK](https://link.amazon/B0hZhjNyc) | [Option 1](https://s.click.aliexpress.com/e/_c4p8ZPoV) / [Option 2](https://s.click.aliexpress.com/e/_c4dHlGBn) |
| **Orange Pi 4 Pro** A733 4GB LPDDR5 | [View on Amazon UK](https://link.amazon/B06UU20Qb) | [View on AliExpress](https://s.click.aliexpress.com/e/_c4U0EGFn) |
| **Orange Pi 4 Pro** A733 6GB LPDDR5 | [View on Amazon UK](https://link.amazon/B0bECXiAs) | [View on AliExpress](https://www.aliexpress.com/item/1005010641470922.html) |
| **Orange Pi 4 Pro** A733 12GB LPDDR5 | [View on Amazon UK](https://link.amazon/B0bywWlQg) | [View on AliExpress](https://www.aliexpress.com/item/1005010627145643.html) |
| **Banana Pi BPI-M8A** Allwinner A733 (64GB eMMC / 4GB) | [View on Amazon UK](https://link.amazon/B03AXIbgG) | [View on AliExpress](https://s.click.aliexpress.com/e/_c4SgEV6Z) |
| **Banana Pi BPI-M8B** Allwinner A733 (16MB SPI NOR Flash) | [View on Amazon UK](https://link.amazon/B0favOOJ0) | [View on AliExpress](https://s.click.aliexpress.com/e/_c4SgEV6Z) |

---

## Intended Use, Safety-Critical Applications & Commercial Engineering

### Community Development & Feasibility Scope

This project provides experimental Linux kernel configurations, bootloader integrations, and operating-system images primarily intended for personal use, education, research, community development, and initial hardware feasibility evaluation.

The publicly maintained configurations focus on general-purpose single-board computers. Safety-critical CAN-based control, GNSS/IMU navigation integration, and `PREEMPT_RT` flight-control functionality are outside the project's supported and validated scope. General-purpose upstream kernel drivers may be included for community and development purposes.

### Commercial & Industrial Engineering

The project's publicly available source code remains governed by its respective open-source licenses, including all applicable rights concerning commercial use, modification, and redistribution.

However, commercial deployment does **not** constitute an entitlement to engineering assistance, dedicated development, production validation, or ongoing maintenance from the project maintainer. The following services are available only through separately negotiated commercial engineering arrangements:

- Customer-specific SoM and carrier-board enablement
- OEM/ODM hardware integration and BSP customization
- Dedicated kernel and firmware development
- Industrial graphics and multimedia integration
- Production qualification and regression testing
- Security maintenance and long-term software support
- Contractual support commitments and service-level agreements

Hardware manufacturers and commercial integrators interested in technical evaluation or engineering collaboration are welcome to contact the maintainer via **[commercial.raccoon.ing](https://commercial.raccoon.ing/#contact)** (or `support@raccoon.ing`).

### Safety-Critical and High-Reliability Applications

> [!CAUTION]
> These experimental builds have **not** been developed, validated, or certified for safety-critical or high-reliability operation.

The maintainer does **not** certify customer products, issue regulatory or safety approvals, or provide formal compliance sign-off (e.g., safety, medical, rail, or aviation certification). Engineering and BSP support can be provided to help prepare a product for commercial support, but **certification, testing, and regulatory compliance remain the sole responsibility of the manufacturer/integrator**. The project does not provide safety assurance, certification, or engineering support for applications involving:

- Medical or life-support equipment
- Railway control and signaling
- Aviation and aerospace systems
- Nuclear facilities or critical infrastructure
- Military or defense systems
- Weapons systems
- UAVs, drones, or autonomous flight-control systems

These configurations must not be represented as certified, fault-tolerant, or suitable for safety-critical deployment. Any organization independently adapting the software for regulated applications is responsible for its own engineering validation, regulatory compliance, risk assessment, and applicable licensing obligations.

### Upstream Open-Source Licensing

Linux kernel components, U-Boot, and third-party GPL, MIT, BSD, and other licensed software retain their respective upstream licensing terms. Nothing in this policy modifies, supersedes, or restricts rights granted under those licenses. See [LICENSE](LICENSE) for further information.

> [!WARNING]
> ## Warranty & Liability Disclaimer
>
> **THE SOFTWARE, BOOTLOADERS, KERNEL BUILDS, DEVICE TREES, AND DISK IMAGES IN THIS REPOSITORY ARE PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED**, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE, AND NON-INFRINGEMENT.
>
> These builds are experimental and actively developed for Allwinner A733 hardware. **Flashing bootloaders, kernels, or images carries inherent risk** (including boot failure, hardware damage, or data loss). **Use entirely at your own risk** — always back up your data before flashing. In no event shall the authors or contributors be liable for any claim, damages, or other liability arising from the use of these files.
