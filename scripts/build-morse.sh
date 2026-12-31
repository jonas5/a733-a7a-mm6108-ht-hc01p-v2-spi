#!/usr/bin/env bash
set -euo pipefail

# Build the Morse Micro out-of-tree driver (morse.ko).
#
# Usage:
#   ./build.sh                  # build
#   ./build.sh clean            # clean
#   JOBS=8 DEBUG=n ./build.sh   # override defaults
#
# Notes:
# - CONFIG_MORSE_VENDOR_COMMAND is enabled by default because this source
#   references morse_vendor_* symbols from mac/wiphy/command paths.
# - If the kernel headers were prepared with host tools for the wrong CPU arch
#   (e.g. x86_64 tools on an arm64 host), rebuild scripts/basic/fixdep,
#   scripts/kconfig/conf, and scripts/mod/modpost in KERNEL_SRC first.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

ARCH="${ARCH:-arm64}"
KERNEL_SRC="${KERNEL_SRC:-/lib/modules/$(uname -r)/build}"
JOBS="${JOBS:-$(nproc 2>/dev/null || echo 4)}"
DEBUG="${DEBUG:-y}"
LOG="${LOG:-/tmp/morse-build.log}"

CONFIG_WLAN_VENDOR_MORSE="${CONFIG_WLAN_VENDOR_MORSE:-m}"
CONFIG_MORSE_SPI="${CONFIG_MORSE_SPI:-y}"
CONFIG_MORSE_USER_ACCESS="${CONFIG_MORSE_USER_ACCESS:-y}"
CONFIG_MORSE_VENDOR_COMMAND="${CONFIG_MORSE_VENDOR_COMMAND:-y}"

make_args=(
  -j"$JOBS"
  "ARCH=$ARCH"
  "KERNEL_SRC=$KERNEL_SRC"
  "DEBUG=$DEBUG"
  "CONFIG_WLAN_VENDOR_MORSE=$CONFIG_WLAN_VENDOR_MORSE"
  "CONFIG_MORSE_SPI=$CONFIG_MORSE_SPI"
  "CONFIG_MORSE_USER_ACCESS=$CONFIG_MORSE_USER_ACCESS"
  "CONFIG_MORSE_VENDOR_COMMAND=$CONFIG_MORSE_VENDOR_COMMAND"
)

if [[ "${1:-}" == "clean" ]]; then
  # Upstream clean also tries to clean ./tests (not always present in this tree).
  if [[ -d tests ]]; then
    exec make "${make_args[@]}" clean
  fi
  make -C "$KERNEL_SRC" M="$SCRIPT_DIR" clean
  rm -f dot11ah/*.o dot11ah/.*.cmd .tmp_versions Modules.symvers modules.order Module.symvers
  echo "Clean complete."
  exit 0
fi

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  sed -n '2,20p' "$0"
  exit 0
fi

echo "Building morse.ko"
echo "  ARCH=$ARCH"
echo "  KERNEL_SRC=$KERNEL_SRC"
echo "  JOBS=$JOBS DEBUG=$DEBUG"
echo "  SPI=$CONFIG_MORSE_SPI USER_ACCESS=$CONFIG_MORSE_USER_ACCESS VENDOR_COMMAND=$CONFIG_MORSE_VENDOR_COMMAND"
echo "  LOG=$LOG"
echo

set -o pipefail
make "${make_args[@]}" "$@" 2>&1 | tee "$LOG"

echo
echo "Built: $SCRIPT_DIR/morse.ko"
