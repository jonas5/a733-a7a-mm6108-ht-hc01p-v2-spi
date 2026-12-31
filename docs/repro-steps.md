# Reproduction steps

## Hardware / setup

- Radxa Cubie A7A (Allwinner sun60iw2), UEFI boot
- HT-HC01P v2 Wi-Fi HaLow module (MM6108IQ) connected over SPI bus 1 (`spi1.0`)
- Device tree node compatible `morsemicro,mm6108-spi` with reset/power/spi-irq GPIOs
- Morse firmware + BCF present: `/lib/firmware/morse/mm6108.bin`, `/lib/firmware/morse/bcf_HC01P-V2.bin`
- morse_driver source at `/usr/src/morse_driver` (or a clean checkout of
  https://github.com/MorseMicro/morse_driver at `ed925e2`)

## 1. Reproduce the failure (stock timing)

```sh
# as root
modprobe -r morse 2>/dev/null || true
modprobe morse bcf=bcf_HC01P-V2.bin enable_ext_xtal_init=1 spi_clock_speed=1000000
sleep 4
dmesg | tail -120
```

Expected (broken): repeated `MORSE SPI ACK DEBUG ... unexpected response`,
`spi: cmd53_write ... (ret:-71)`, then
`morse_firmware_prepare failed: -5` / `morse_spi_probe: probe failed (ret:-5)`.
No `wlan` interface for the morse device.

## 2. Confirm workaround (larger response window)

```sh
modprobe -r morse 2>/dev/null || true
modprobe morse bcf=bcf_HC01P-V2.bin enable_ext_xtal_init=1 spi_clock_speed=1000000 \
  spi_post_write_status_bytes=64 spi_inter_block_delay_bytes=64
sleep 6
dmesg | tail -120
iw dev
```

Expected (working): firmware/BCF load messages, no ACK debug errors, morse
interface appears (`wlanX` / phyX bound to `morse_spi`).

## 3. Build patched driver

```sh
cd /usr/src/morse_driver
# apply patch from this repro package
git apply /path/to/repro/patches/0001-spi-increase-cmd53-write-data-response-window.patch
./build.sh
cp morse.ko /lib/modules/$(uname -r)/extra/morse.ko
depmod -a
```

Then repeat step 2 (or load with your preferred params).

## 4. Collect logs

```sh
./scripts/reproduce.sh collect
```

## Modprobe config

See `conf/morse.conf.broken` (original) and `conf/morse.conf.working` (workaround).
