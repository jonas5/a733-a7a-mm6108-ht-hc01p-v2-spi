#!/usr/bin/env bash
set -euo pipefail

# Apply the SPI CMD53 write data-response window patch to a morse_driver
# checkout, build, install, and reload.
#
# Usage:
#   ./scripts/apply-fix-build-install.sh /path/to/morse_driver

DRIVER_DIR="${1:-/usr/src/morse_driver}"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PATCH="$REPO_DIR/patches/0001-spi-increase-cmd53-write-data-response-window.patch"

if [[ ! -d "$DRIVER_DIR" ]]; then
  echo "morse_driver dir not found: $DRIVER_DIR" >&2
  exit 1
fi

echo "Applying patch to $DRIVER_DIR"
cd "$DRIVER_DIR"
if git apply --check "$PATCH" 2>/dev/null; then
  git apply "$PATCH"
  echo "Patch applied."
else
  echo "Patch did not apply cleanly (may already be applied). Continuing." >&2
fi

echo "Building..."
./build.sh

echo "Installing..."
cp morse.ko "/lib/modules/$(uname -r)/extra/morse.ko"
depmod -a

echo "Reloading module with working params..."
modprobe -r morse 2>/dev/null || rmmod morse 2>/dev/null || true
modprobe morse bcf=bcf_HC01P-V2.bin enable_ext_xtal_init=1 spi_clock_speed=1000000 \
  spi_post_write_status_bytes=64 spi_inter_block_delay_bytes=64

sleep 6
dmesg | tail -80
iw dev || true
