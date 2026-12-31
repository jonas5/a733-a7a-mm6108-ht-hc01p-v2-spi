# Analysis: HT-HC01P v2 SPI CMD53 write data-ACK timeout

## Symptom

When loading the Morse Micro `morse` SPI driver for an HT-HC01P v2 (MM6108IQ,
mini-PCIe form factor, used over SPI) on a Radxa Cubie A7A (Allwinner sun60iw2,
SPI1 `2541000.spi`, GPIO-attached module), probe fails during firmware/BCF
download with:

```
MORSE SPI ACK DEBUG: first=0xff current=unexpected response
morse_spi_find_data_ack failed
morse_spi_cmd53_write failed
morse_spi spi1.0: spi: cmd53_write fn=2 0x00000000:15 r=0x10050002 b=0x00100002 (ret:-71)
morse_spi spi1.0: morse_spi_dm_write failed -71
...
MORSE SPI ACK DEBUG: first=0x00 current=unexpected response   (subsequent writes)
...
morse_spi spi1.0: morse_firmware_prepare failed: -5
morse_spi_probe: probe failed (ret:-5)
```

See `logs/dmesg-failure-default-window.log`.

## Meaning of the debug line

`morse_spi_find_data_ack()` (`spi.c`) scans the RX buffer after a CMD53 write
for the SDIO-SPI data response token. A valid accepted token is
`SPI_RESPONSE_ACCEPTED` = `(2<<1)|1 = 0x05` (masked with `0x1f`).

- `first=0xff current=unexpected response` / "all FF/no response": the transfer
  window contained only `0xFF` until the end — **no data-response token was seen**.
  The command/R1 phase already succeeded (the code checks R1 before searching for
  the data ACK), so the chip accepted the command but the host did not clock/read
  long enough (or the chip was not ready in time) to capture the data token.
- `first=0x00 current=unexpected response`: the first non-`0xFF` byte was `0x00`,
  not a valid token. After the first missed token the SPI transaction state is
  desynced (MISO held low / misaligned), so subsequent writes cascade-fail.

The failure returns `-EPROTO` (`-71`) from `morse_spi_cmd53_write()`, causing
firmware download to fail with `-EIO`/`-5`.

## Root cause (timing)

For byte-mode CMD53 writes (`block == 0`) the driver appended only
`spi_post_write_status_bytes` extra clock bytes after the data+CRC. The default
was **4 bytes** (32 SPI clocks). At 1 MHz on this GPIO-SPI + external-XTAL init
setup that window is too small for the MM6108 to produce the data-response token
reliably during firmware download.

Block writes used `mspi->inter_block_delay_bytes` (derived from
`MM6108_SPI_INTER_BLOCK_DELAY_NANO_S = 40000 ns` => ~5 bytes at 1 MHz). Also
small.

The driver does add a large `XTAL_TRANSFER_DELAY_BYTES` (4096) pad during ext
XTAL init, but only while `xtal_init_bus_trans_delay_ms` is non-zero;
`mm610x_ext_xtal_init()` clears it when XTAL init completes. Firmware download
continues after that point with only the small 4/5-byte window.

## Fix / workaround

1. Raise `spi_post_write_status_bytes` default from 4 to 16.
2. For byte-mode CMD53 writes use `max(spi_post_write_status_bytes,
   mspi->inter_block_delay_bytes)` so the window scales with the configured
   inter-block delay.

Patch: `patches/0001-spi-increase-cmd53-write-data-response-window.patch`.

On this board the safe runtime value that completed probe was:

```
spi_post_write_status_bytes=64 spi_inter_block_delay_bytes=64
```

(16 default was not enough on this specific board/wiring; 64 was.)

## Confirmed working load

```
modprobe morse bcf=bcf_HC01P-V2.bin enable_ext_xtal_init=1 spi_clock_speed=1000000 \
  spi_post_write_status_bytes=64 spi_inter_block_delay_bytes=64
```

Result: firmware+BCF load, probe completes, `wlan1` (phy6, morse_spi) appears.
See `logs/dmesg-success-64byte-window.log`.

## Environment

- Board: Radxa Cubie A7A (Allwinner sun60iw2)
- Kernel: 7.4.0-sun60iw2 aarch64 (UEFI boot)
- SPI controller: `2541000.spi` (sunxi-spi-ng), `spi1.0`
- DT compatible: `morsemicro,mm6108-spi`
- Module: HT-HC01P V2 Wi-Fi HaLow (MM6108IQ), SPI over GPIO/Mini-PCIe carrier
- Morse driver: `0-rel_mm6108_2_3_0_2026_Nov_08` (morse_driver git `ed925e2`)
- BCF: `bcf_HC01P-V2.bin` (crc32 0x31300b81)
- Firmware: `mm6108.bin` (crc32 0x70f1415e)

## Notes / open items

- The patched default (16) improves the window but was insufficient on this
  target; 64 was required. Consider defaulting higher for MM610x/ext-xtal/SPI
  or making the byte-mode path use the same generous window as block mode.
- A proper fix should also consider keeping extra clock padding active for the
  first post-XTAL-init transactions (the existing 4096-byte XTAL delay pad is
  disabled once `mm610x_ext_xtal_init()` clears `xtal_init_bus_trans_delay_ms`).
- Hardware signal quality (3.3V supply stability, ground, short SPI wiring,
  RESET/IRQ wiring per DT) can produce identical symptoms and should be ruled
  out.
