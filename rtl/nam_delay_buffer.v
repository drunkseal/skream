// ============================================================================
// Project Skream - Neural Amp Modeler (NAM) A2 Hardware Accelerator
// Module: nam_delay_buffer.v
// Description: Synchronous circular delay buffer mapping to FPGA Block RAM.
//              Stores historical audio samples for causal dilated convolutions.
// ============================================================================

`timescale 1ns / 1ps

module nam_delay_buffer #(
    parameter DATA_WIDTH = 16,
    parameter MAX_DELAY  = 512,
    parameter ADDR_WIDTH = 9    // 2^9 = 512
)(
    input  wire                         clk,
    input  wire                         rst_n,
    input  wire                         sample_tick,    // Active-high 1-cycle pulse per audio sample
    input  wire [ADDR_WIDTH-1:0]        dilation,       // Dilation factor (depth)
    input  wire signed [DATA_WIDTH-1:0] in_sample,      // Current input sample x[n]
    output reg  signed [DATA_WIDTH-1:0] delayed_sample  // Delayed sample x[n - d]
);

    // Circular dual-port RAM
    reg signed [DATA_WIDTH-1:0] mem [0:MAX_DELAY-1];
    reg [ADDR_WIDTH-1:0] wr_ptr;
    wire [ADDR_WIDTH-1:0] rd_ptr;

    // The read pointer points 'dilation' positions behind the current write pointer
    assign rd_ptr = wr_ptr - dilation;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr         <= {ADDR_WIDTH{1'b0}};
            delayed_sample <= {DATA_WIDTH{1'b0}};
        end else if (sample_tick) begin
            // Synchronous write & read
            mem[wr_ptr]    <= in_sample;
            delayed_sample <= mem[rd_ptr];
            wr_ptr         <= wr_ptr + 1'b1;
        end
    end

endmodule
