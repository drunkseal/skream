# Project Skream

**Project Skream** is an open-source, synthesizable Verilog implementation of **Neural Amp Modeler (NAM) Architecture 2 (A2)** designed for ultra-low latency real-time digital guitar amplifier and distortion emulation on FPGAs and ASICs.

Audio input and output are handled via standard **I2S (Inter-IC Sound)** bus interfaces, suitable for direct connection to standard audio codecs, ADCs, and DACs (e.g. WM8731, CS4344, PCM5102, ADAU1761, ES9023).

---

## Architecture Overview

```
                                      +---------------------------------------------+
                                      |              True Bypass Mux                |
                                      +---------------------------------------------+
                                                             |
                                                             v (bypass_sw)
[I2S ADC] ---> [i2s_rx] ---> [Gain Boost] ---> [NAM A2 Engine] ---> [i2s_tx] ---> [I2S DAC]
   (BCLK,         |              (+6dB)                |                ^
   LRCLK,       rx_left                                |                |
   SDATA_IN)      +------------------------------------+----------------+
```

### The NAM A2 Neural Core (`nam_core.v`)

1. **Fixed-Point Arithmetic:** Full **Q1.15 signed fixed-point** pipeline (16-bit word size, 1 sign bit, 15 fractional bits) representing audio signals in $[-1.0, +1.0)$. Internal Multiply-Accumulate operations use 32-bit registers with saturation protection.
2. **Dilated Causal Convolutions:** 6 cascaded residual layers with exponential dilation factors:
   * **Layer 0:** Dilation = 1
   * **Layer 1:** Dilation = 2
   * **Layer 2:** Dilation = 4
   * **Layer 3:** Dilation = 8
   * **Layer 4:** Dilation = 16
   * **Layer 5:** Dilation = 32
3. **Circular Dual-Port RAM Buffers:** History storage $x[n - d]$ is synthesized directly into FPGA Block RAMs (BRAM).
4. **PReLU Activation (`nam_prelu.v`):** Efficient non-linear activation unit ($y = x \text{ if } x \ge 0 \text{ else } \alpha \cdot x$) replacing heavy $\tanh$/sigmoid approximations.
5. **Residual & Skip Connections:** Every layer produces a residual output for the subsequent layer and a skip output summed into a 32-bit accumulator for the final output head.
6. **I2S Receiver & Transmitter (`i2s_rx.v`, `i2s_tx.v`):** Standard Philips I2S slave interfaces synchronized to the master clock domain via edge-detection and 1-BCLK delay alignment.

---

## Directory Structure

```
skream/
├── rtl/
│   ├── skream_top.v         # Top-level SoC integrating I2S Rx/Tx, NAM Core, and controls
│   ├── nam_core.v           # 6-layer dilated WaveNet/A2 neural amp engine
│   ├── nam_layer.v          # Dilated Conv1D residual layer cell
│   ├── nam_delay_buffer.v   # Dual-port circular delay RAM for dilated history
│   ├── nam_prelu.v          # Q1.15 PReLU activation unit with saturation
│   ├── nam_weight_rom.v     # Weight storage ROM (preloaded via $readmemh)
│   ├── i2s_rx.v             # Standard Philips I2S Receiver (ADC interface)
│   └── i2s_tx.v             # Standard Philips I2S Transmitter (DAC interface)
├── sim/
│   └── tb_skream_top.v      # Self-checking testbench with simulated I2S audio frames
├── scripts/
│   ├── convert_nam_weights.py # Python utility to quantize .nam models to Q1.15 hex
│   └── run_sim.sh           # Simulation runner using iverilog and vvp
└── README.md
```

---

## Signal Pinout

| Port Name | Direction | Width | Description |
| :--- | :---: | :---: | :--- |
| `clk` | Input | 1 | Master system clock (50 MHz default, supports 12 to 100 MHz) |
| `rst_n` | Input | 1 | Master asynchronous active-low reset |
| `i2s_bclk` | Input | 1 | Audio bit clock (e.g. 3.072 MHz for 48 kHz / 64 BCLK frames) |
| `i2s_lrclk` | Input | 1 | Audio Left/Right word clock (48 kHz, Low = Left, High = Right) |
| `i2s_sdata_in` | Input | 1 | Serial guitar audio bitstream from ADC |
| `i2s_sdata_out`| Output | 1 | Serial processed audio bitstream to DAC |
| `bypass_sw` | Input | 1 | Hardware bypass switch (`1` = clean guitar pass-through, `0` = NAM amp) |
| `gain_boost` | Input | 1 | Overdrive boost (`1` = +6dB input gain, `0` = unity) |
| `clip_led` | Output | 1 | Status LED: illuminates when amp output saturates/clips |
| `heartbeat_led`| Output | 1 | Status LED: blinks at ~1 Hz to indicate active DSP processing |

---

## Verification & Simulation

To compile and run the simulation using **Icarus Verilog**:

```bash
chmod +x scripts/run_sim.sh
./scripts/run_sim.sh
```

To inspect the generated waveform in **GTKWave**:

```bash
gtkwave skream_waveform.vcd
```

---

## Loading Custom Models

To convert a `.nam` model file into Q1.15 hexadecimal memory coefficients for FPGA synthesis:

```bash
python3 scripts/convert_nam_weights.py my_amp.nam rtl/model_weights.hex
```

Then in `rtl/nam_weight_rom.v`:
```verilog
initial begin
    $readmemh("model_weights.hex", rom);
end
```
