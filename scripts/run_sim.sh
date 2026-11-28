#!/usr/bin/env bash
# ============================================================================
# Project Skream - Simulation Runner Script
# Compiles and runs tb_skream_top with Icarus Verilog
# ============================================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"

echo "=== Compiling Project Skream with iverilog ==="

iverilog -g2012 \
    -o "$ROOT_DIR/skream_sim" \
    "$ROOT_DIR/rtl/nam_prelu.v" \
    "$ROOT_DIR/rtl/nam_delay_buffer.v" \
    "$ROOT_DIR/rtl/nam_layer.v" \
    "$ROOT_DIR/rtl/nam_weight_rom.v" \
    "$ROOT_DIR/rtl/nam_core.v" \
    "$ROOT_DIR/rtl/i2s_rx.v" \
    "$ROOT_DIR/rtl/i2s_tx.v" \
    "$ROOT_DIR/rtl/skream_top.v" \
    "$ROOT_DIR/sim/tb_skream_top.v"

echo "=== Running Simulation with vvp ==="
vvp "$ROOT_DIR/skream_sim"

echo "=== Simulation Complete ==="
if [ -f "$ROOT_DIR/skream_waveform.vcd" ]; then
    echo "Waveform file created: $ROOT_DIR/skream_waveform.vcd"
fi
