// ============================================================================
// Project Skream - Neural Amp Modeler (NAM) A2 Hardware Accelerator
// Module: i2s_tx.v
// Description: Standard Philips I2S Transmitter (Slave/Synchronous to system clk).
//              - Shifts out parallel 16-bit audio samples onto SDATA.
//              - Implements 1-BCLK delay after LRCLK edge.
//              - Drives serial bits on BCLK falling edges.
// ============================================================================

`timescale 1ns / 1ps

module i2s_tx (
    input  wire                   clk,             // System clock
    input  wire                   rst_n,           // Active-low reset
    
    // I2S Bus Inputs
    input  wire                   i2s_bclk,        // Audio bit clock
    input  wire                   i2s_lrclk,       // Audio word clock (Low = Left, High = Right)
    output reg                    i2s_sdata,       // Serial audio output
    
    // Parallel Audio Sample Inputs
    input  wire signed [15:0]     left_sample,     // Left audio channel to send
    input  wire signed [15:0]     right_sample     // Right audio channel to send
);

    // Synchronize I2S inputs
    reg [2:0] bclk_sync;
    reg [2:0] lrclk_sync;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            bclk_sync  <= 3'b0;
            lrclk_sync <= 3'b0;
        end else begin
            bclk_sync  <= {bclk_sync[1:0], i2s_bclk};
            lrclk_sync <= {lrclk_sync[1:0], i2s_lrclk};
        end
    end

    wire bclk_falling = (bclk_sync[2:1] == 2'b10);
    wire lrclk_change = (lrclk_sync[2] != lrclk_sync[1]);

    reg [31:0] shift_reg;
    reg [5:0]  bit_cnt;
    reg        delay_slot;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            i2s_sdata  <= 1'b0;
            shift_reg  <= 32'd0;
            bit_cnt    <= 6'd0;
            delay_slot <= 1'b0;
        end else begin
            if (lrclk_change) begin
                delay_slot <= 1'b1;
                bit_cnt    <= 6'd0;
                // If lrclk is now low (0), prepare Left channel; if high (1), prepare Right channel
                if (lrclk_sync[1] == 1'b0) begin
                    shift_reg <= {left_sample, 16'b0};
                end else begin
                    shift_reg <= {right_sample, 16'b0};
                end
            end else if (bclk_falling) begin
                if (delay_slot) begin
                    // 1-BCLK guard period after LRCLK transition
                    delay_slot <= 1'b0;
                    i2s_sdata  <= shift_reg[31];
                    shift_reg  <= {shift_reg[30:0], 1'b0};
                end else if (bit_cnt < 6'd31) begin
                    i2s_sdata  <= shift_reg[31];
                    shift_reg  <= {shift_reg[30:0], 1'b0};
                    bit_cnt    <= bit_cnt + 1'b1;
                end else begin
                    i2s_sdata  <= 1'b0;
                end
            end
        end
    end

endmodule
