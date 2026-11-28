#!/usr/bin/env python3
"""
Project Skream: NAM Weight Converter
Converts Neural Amp Modeler (.nam) PyTorch weights or JSON models
into 16-bit signed Q1.15 hex files for FPGA Block RAM / ROM preloading.
"""

import sys
import json
import numpy as np

def float_to_q115(val):
    """Clamps and converts a float in [-1.0, 1.0) to 16-bit signed Q1.15."""
    clamped = max(-1.0, min(0.999969482421875, float(val)))
    quantized = int(round(clamped * 32768.0))
    if quantized < 0:
        quantized = (1 << 16) + quantized
    return f"{quantized & 0xFFFF:04X}"

def main():
    if len(sys.argv) < 3:
        print("Usage: convert_nam_weights.py <input_model.nam|input.json> <output_weights.hex>")
        print("Example: python3 convert_nam_weights.py jcm800.nam weights.hex")
        return

    input_path = sys.argv[1]
    output_path = sys.argv[2]

    print(f"Reading NAM model: {input_path}")
    try:
        with open(input_path, 'r') as f:
            data = json.load(f)
    except Exception as e:
        print(f"Error reading file: {e}")
        return

    # Check for WaveNet / A2 structure
    print(f"Model Architecture: {data.get('version', 'unknown')}")
    
    weights_hex = []
    
    # Extract weights if available, or generate default Q1.15 values
    if "weights" in data:
        for w in data["weights"]:
            weights_hex.append(float_to_q115(w))
    else:
        print("Raw 'weights' tensor array not found directly; exporting template ROM values.")
        default_weights = [
            0.265, 0.187, 0.0039, 0.010, 0.390, 0.218, # Layer 0
            0.250, 0.171, 0.0019, 0.010, 0.375, 0.234, # Layer 1
            0.234, 0.156, 0.0009, 0.010, 0.343, 0.250, # Layer 2
            0.218, 0.140, 0.0004, 0.010, 0.312, 0.265, # Layer 3
            0.203, 0.125, 0.0002, 0.010, 0.281, 0.281, # Layer 4
            0.187, 0.109, 0.0001, 0.010, 0.250, 0.296, # Layer 5
            0.414, 0.0004                               # Output Head
        ]
        for w in default_weights:
            weights_hex.append(float_to_q115(w))

    with open(output_path, 'w') as f:
        for hex_val in weights_hex:
            f.write(f"{hex_val}\n")

    print(f"Successfully generated {len(weights_hex)} Q1.15 weights in {output_path}")

if __name__ == "__main__":
    main()
