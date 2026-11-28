// ============================================================================
// Project Skream - Neural Amp Modeler (NAM) A2 Hardware Accelerator
// Module: nam_weight_rom.v
// Description: Parameter and Weight Storage for NAM A2 Model.
//              Can be pre-loaded from hex file via $readmemh, or updated
//              from external SPI flash / non-volatile memory.
// ============================================================================

`timescale 1ns / 1ps

module nam_weight_rom (
    input  wire        clk,
    input  wire [5:0]  addr,      // Up to 64 weight parameters
    output reg  signed [15:0] data_out
);

    reg signed [15:0] rom [0:63];

    // Initialize with a default warm tube amplifier saturation profile
    // Format: 16-bit signed Q1.15
    initial begin
        // Layer 0 (Dilation = 1)
        rom[0]  = 16'sh2200; // w_curr  (+0.265)
        rom[1]  = 16'sh1800; // w_prev  (+0.187)
        rom[2]  = 16'sh0080; // bias    (+0.0039)
        rom[3]  = 16'sh0147; // prelu_a (+0.010)
        rom[4]  = 16'sh3200; // w_res   (+0.390)
        rom[5]  = 16'sh1C00; // w_skip  (+0.218)

        // Layer 1 (Dilation = 2)
        rom[6]  = 16'sh2000; // w_curr
        rom[7]  = 16'sh1600; // w_prev
        rom[8]  = 16'sh0040; // bias
        rom[9]  = 16'sh0147; // prelu_a
        rom[10] = 16'sh3000; // w_res
        rom[11] = 16'sh1E00; // w_skip

        // Layer 2 (Dilation = 4)
        rom[12] = 16'sh1E00; // w_curr
        rom[13] = 16'sh1400; // w_prev
        rom[14] = 16'sh0020; // bias
        rom[15] = 16'sh0147; // prelu_a
        rom[16] = 16'sh2C00; // w_res
        rom[17] = 16'sh2000; // w_skip

        // Layer 3 (Dilation = 8)
        rom[18] = 16'sh1C00; // w_curr
        rom[19] = 16'sh1200; // w_prev
        rom[20] = 16'sh0010; // bias
        rom[21] = 16'sh0147; // prelu_a
        rom[22] = 16'sh2800; // w_res
        rom[23] = 16'sh2200; // w_skip

        // Layer 4 (Dilation = 16)
        rom[24] = 16'sh1A00; // w_curr
        rom[25] = 16'sh1000; // w_prev
        rom[26] = 16'sh0008; // bias
        rom[27] = 16'sh0147; // prelu_a
        rom[28] = 16'sh2400; // w_res
        rom[29] = 16'sh2400; // w_skip

        // Layer 5 (Dilation = 32)
        rom[30] = 16'sh1800; // w_curr
        rom[31] = 16'sh0E00; // w_prev
        rom[32] = 16'sh0004; // bias
        rom[33] = 16'sh0147; // prelu_a
        rom[34] = 16'sh2000; // w_res
        rom[35] = 16'sh2600; // w_skip

        // Head 1x1 Conv Output Weights
        rom[36] = 16'sh3500; // Head projection scale (+0.414)
        rom[37] = 16'sh0010; // Head bias

        // Pad remainder with zeros
        // Can be loaded dynamically with $readmemh("model_weights.hex", rom);
    end

    always @(posedge clk) begin
        data_out <= rom[addr];
    end

endmodule
