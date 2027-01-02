# DTB / UEFI notes (board.dtb)

This board boots via **UEFI** (not the Radxa `/boot/radxaEnv.txt` overlay flow).
The DTB provided to the kernel is the UEFI board DTB (live FDT exposed at
`/sys/firmware/fdt`). The `/boot/radxaEnv.txt` present on disk is not the active
boot mechanism for this setup.

## Files included

- `dts/board.dtb.orig` / `dts/board.dtb.orig.dts` — original board DTB (before
  Morse SPI wiring), as found at `/boot/board.dtb.orig`.
- `dts/board-live.dtb` / `dts/board-live.dts` — live DTB captured from
  `/sys/firmware/fdt` on the working system (includes the Morse SPI node).
- `dts/board-morse-spi1.diff` — unified diff (`orig` -> `live`) showing the
  exact DT changes needed for the HT-HC01P v2.

## What the DTB must contain

The MM6108 is on Allwinner SPI1 (`/soc@3000000/spi@2541000`) as `spi1.0` with a
Morse-compatible node and the SPI1 pinmux:

```dts
/* pinctrl */
spi1_pins {
    pins = "PD10", "PD11", "PD12", "PD13";
    function = "spi1";
    allwinner,drive = <0x01>;
    phandle = <0x200>;
};

/* spi1 controller */
spi@2541000 {
    pinctrl-names = "default";
    pinctrl-0 = <0x200>;
    status = "okay";
    /* ... standard sunxi-spi-v1.4 props ... */

    mm6108@0 {
        compatible = "morsemicro,mm6108-spi";
        reg = <0x00>;
        spi-max-frequency = <10000000>; /* 10 MHz max; driver was run at 1 MHz for bring-up */
        reset-gpios = <&pio 0x0a 0x05 0x00>;   /* PK5 (PIN_29) */
        spi-irq-gpios = <&r_pio 0x00 0x0a 0x00>; /* PL10 (PIN_22) */
        power-gpios = <&pio 0x09 0x16 0x00 &pio 0x03 0x0e 0x00>; /* PJ22 (PIN_5), PD14 (PIN_26) */
        status = "okay";
    };
};
```

(Exact phandle/label names may differ across DTB builds; the important parts are
the compatible, reg, spi-max-frequency, reset/spi-irq/power GPIOs, and SPI1
enabled with the PD10-PD13 pinmux.)

## Confirmed live values (this board)

- `compatible`: `morsemicro,mm6108-spi`
- `reg`: `0` (spi1.0)
- `spi-max-frequency`: `10000000` (10 MHz; bring-up used `spi_clock_speed=1000000` module param)
- `reset-gpios`: `0x4a 0x0a 0x05 0x00` (`&pio` PK5, header pin 29)
- `spi-irq-gpios`: `0x47 0x00 0x0a 0x00` (`&r_pio` PL10, header pin 22)
- `power-gpios`: `0x4a 0x09 0x16 0x00 0x4a 0x03 0x0e 0x00` (`&pio` PJ22 pin 5 / PD14 pin 26)
- SPI1 pins: `PD10 PD11 PD12 PD13`, function `spi1`

## Applying

Because boot is UEFI, update the DTB that UEFI loads (the board DTB), not
radxa overlays. Keep a backup of the original DTB. On this system the relevant
files were under `/boot/board*.dtb` (see `board.dtb.orig`); the exact UEFI DTB
path depends on the board's UEFI configuration.

To decompile/recompile:

```sh
dtc -I dtb -O dts -o board.dts board.dtb
# edit board.dts
dtc -I dts -O dtb -o board.dtb board.dts
```
