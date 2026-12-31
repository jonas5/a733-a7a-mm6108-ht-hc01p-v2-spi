#!/usr/bin/env bash
set -euo pipefail

# Reproduce the HT-HC01P v2 (MM6108) SPI data-ACK timeout with the stock
# morse_driver defaults, then load with the timing workaround.
#
# Run as root on the target board.
#
# Usage:
#   ./scripts/reproduce.sh broken   # reproduce failure (default driver timing)
#   ./scripts/reproduce.sh fixed    # load with working timing params
#   ./scripts/reproduce.sh collect  # collect logs to logs/

MODE="${1:-broken}"
BCF="${BCF:-bcf_HC01P-V2.bin}"
SPEED="${SPI_CLOCK_SPEED:-1000000}"

log() { printf '\n[%s] %s\n' "$(date -Is)" "$*"; }

collect() {
  mkdir -p logs
  dmesg | tail -200 > logs/dmesg-tail-$(date +%s).log
  uname -a > logs/uname.txt
  cat /proc/device-tree/model 2>/dev/null | tr '\0' '\n' > logs/model.txt || true
  modinfo morse > logs/modinfo.txt 2>/dev/null || true
  lsmod | grep morse > logs/lsmod.txt || true
  ip link > logs/ip-link.txt || true
  iw dev > logs/iw-dev.txt 2>/dev/null || true
  echo "Collected logs in ./logs"
}

case "$MODE" in
  broken)
    log "Unloading morse (if loaded)"
    modprobe -r morse 2>/dev/null || rmmod morse 2>/dev/null || true
    log "Loading morse with stock timing (reproduces ACK timeout)"
    modprobe morse bcf="$BCF" enable_ext_xtal_init=1 spi_clock_speed="$SPEED"
    sleep 4
    dmesg | tail -120
    ;;
  fixed)
    log "Unloading morse (if loaded)"
    modprobe -r morse 2>/dev/null || rmmod morse 2>/dev/null || true
    log "Loading morse with increased CMD53 write response window"
    modprobe morse bcf="$BCF" enable_ext_xtal_init=1 spi_clock_speed="$SPEED" \
      spi_post_write_status_bytes=64 spi_inter_block_delay_bytes=64
    sleep 6
    dmesg | tail -120
    echo
    iw dev || true
    ;;
  collect)
    collect
    ;;
  *)
    echo "Usage: $0 {broken|fixed|collect}" >&2
    exit 2
    ;;
esac
