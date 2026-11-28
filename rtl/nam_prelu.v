// ============================================================================
// Project Skream - Neural Amp Modeler (NAM) A2 Hardware Accelerator
// Module: nam_prelu.v
// Description: Parametric Rectified Linear Unit (PReLU) for Q1.15 fixed-point.
//              PReLU(x) = x if x >= 0 else (alpha * x)
// ============================================================================

`timescale 1ns / 1ps

module nam_prelu (
    input  wire                   clk,
    input  wire                   rst_n,
    input  wire signed [15:0]     in_data,     // Q1.15 input
    input  wire signed [15:0]     alpha,       // Q1.15 negative slope factor
    output reg  signed [15:0]     out_data     // Q1.15 output with saturation
);

    // 16-bit signed * 16-bit signed = 32-bit signed (Q2.30)
    wire signed [31:0] mult_result;
    assign mult_result = in_data * alpha;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_data <= 16'sd0;
        end else begin
            if (in_data >= 16'sd0) begin
                // Non-negative: pass through directly
                out_data <= in_data;
            end else begin
                // Negative: scale by alpha and round/saturate back to Q1.15
                // Check for overflow / saturation on bits [31:30]
                if (mult_result[31] != mult_result[30]) begin
                    out_data <= mult_result[31] ? 16'sh8000 : 16'sh7FFF;
                end else begin
                    out_data <= mult_result[30:15];
                end
            end
        end
    end

endmodule
