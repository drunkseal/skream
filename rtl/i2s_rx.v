// ============================================================================
// Project Skream - Neural Amp Modeler (NAM) A2 Hardware Accelerator
// Module: i2s_rx.v
// Description: Standard Philips I2S Receiver (Slave/Synchronous to system clk).
//              - Samples sdata on BCLK rising edges.
//              - Supports 16-bit to 24-bit audio formats (extracts 16-bit Q1.15).
//              - Accounts for 1-BCLK delay after LRCLK transitions.
// ============================================================================

`timescale 1ns / 1ps

module i2s_rx (
    input  wire                   clk,             // System clock (e.g. 50 MHz)
    input  wire                   rst_n,           // Active-low synchronous/asynchronous reset
    
    // I2S Bus Inputs
    input  wire                   i2s_bclk,        // Bit clock (~3.072 MHz for 48kHz x 64)
    input  wire                   i2s_lrclk,       // Left/Right Word Clock (48 kHz, Low = Left, High = Right)
    input  wire                   i2s_sdata,       // Serial audio bitstream
    
    // Parallel Audio Sample Outputs
    output reg  signed [15:0]     left_sample,     // Left audio channel (Guitar in)
    output reg  signed [15:0]     right_sample,    // Right audio channel
    output reg                    sample_valid     // 1-cycle active-high pulse on new frame ready
);

    // Synchronize I2S inputs to system clock domain
    reg [2:0] bclk_sync;
    reg [2:0] lrclk_sync;
    reg [1:0] sdata_sync;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            bclk_sync  <= 3'b0;
            lrclk_sync <= 3'b0;
            sdata_sync <= 2'b0;
        end else begin
            bclk_sync  <= {bclk_sync[1:0], i2s_bclk};
            lrclk_sync <= {lrclk_sync[1:0], i2s_lrclk};
            sdata_sync <= {sdata_sync[0], i2s_sdata};
        end
    end

    // Detect edges
    wire bclk_rising  = (bclk_sync[2:1] == 2'b01);
    wire lrclk_change = (lrclk_sync[2] != lrclk_sync[1]);

    // Internal reception registers
    reg [4:0]  bit_cnt;
    reg [23:0] shift_reg;
    reg        first_bit_skip;
    reg        current_channel; // 0 = Left, 1 = Right

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            bit_cnt         <= 5'd0;
            shift_reg       <= 24'd0;
            first_bit_skip  <= 1'b0;
            current_channel <= 1'b0;
            left_sample     <= 16'sd0;
            right_sample    <= 16'sd0;
            sample_valid    <= 1'b0;
        end else begin
            sample_valid <= 1'b0; // Default pulse low

            if (lrclk_change) begin
                // LRCLK changed: reset bit counter, prepare for 1-BCLK standard delay
                bit_cnt         <= 5'd0;
                first_bit_skip  <= 1'b1;
                current_channel <= lrclk_sync[1]; // Next channel to capture
            end else if (bclk_rising) begin
                if (first_bit_skip) begin
                    // Skip the 1st BCLK period after LRCLK change per I2S specification
                    first_bit_skip <= 1'b0;
                end else begin
                    // Shift in data (MSB first)
                    if (bit_cnt < 5'd24) begin
                        shift_reg <= {shift_reg[22:0], sdata_sync[1]};
                        bit_cnt   <= bit_cnt + 1'b1;
                    end

                    // Once 16 MSB bits are captured for the current word, store them
                    if (bit_cnt == 5'd15) begin
                        if (current_channel == 1'b0) begin
                            // Left Channel captured
                            left_sample <= {shift_reg[14:0], sdata_sync[1]};
                        end else begin
                            // Right Channel captured
                            right_sample <= {shift_reg[14:0], sdata_sync[1]};
                            // Trigger sample_valid at the end of complete Left+Right frame
                            sample_valid <= 1'b1;
                        end
                    end
                end
            end
        end
    end

endmodule
