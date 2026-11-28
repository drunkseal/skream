// ============================================================================
// Project Skream - Neural Amp Modeler (NAM) A2 Hardware Accelerator
// Module: nam_layer.v
// Description: Single Dilated Residual WaveNet/A2 Layer
//              Performs:
//                1. Causal Conv1D: z = W_curr*x[n] + W_prev*x[n-d] + bias
//                2. Non-linear Activation: a = PReLU(z)
//                3. Residual output: res_out = x[n] + W_res*a
//                4. Skip output: skip_out = W_skip*a
// ============================================================================

`timescale 1ns / 1ps

module nam_layer #(
    parameter DILATION_DEPTH = 1,
    parameter ADDR_WIDTH     = 9
)(
    input  wire                   clk,
    input  wire                   rst_n,
    input  wire                   sample_tick,     // 1-cycle pulse when in_sample is valid
    input  wire signed [15:0]     in_sample,       // Current input sample x[n] (Q1.15)
    
    // Layer Coefficients (Q1.15 format)
    input  wire signed [15:0]     w_curr,          // Weight for current sample
    input  wire signed [15:0]     w_prev,          // Weight for delayed sample
    input  wire signed [15:0]     bias,            // Layer bias
    input  wire signed [15:0]     prelu_alpha,     // PReLU slope parameter
    input  wire signed [15:0]     w_res,           // Residual projection weight
    input  wire signed [15:0]     w_skip,          // Skip projection weight

    // Layer Outputs (Q1.15)
    output reg  signed [15:0]     res_out,         // Passes to next dilated layer
    output reg  signed [15:0]     skip_out         // Summed into global skip accumulator
);

    // Delayed sample from circular buffer
    wire signed [15:0] delayed_sample;

    nam_delay_buffer #(
        .DATA_WIDTH(16),
        .MAX_DELAY(512),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) u_delay (
        .clk(clk),
        .rst_n(rst_n),
        .sample_tick(sample_tick),
        .dilation(DILATION_DEPTH[ADDR_WIDTH-1:0]),
        .in_sample(in_sample),
        .delayed_sample(delayed_sample)
    );

    // 1. Convolution: z = (x[n] * w_curr) + (x[n-d] * w_prev) + bias
    // Multiplication produces Q2.30; bias in Q1.15 shifted left by 15 is Q2.30
    wire signed [31:0] mult_curr = in_sample * w_curr;
    wire signed [31:0] mult_prev = delayed_sample * w_prev;
    wire signed [31:0] bias_ext  = {{1{bias[15]}}, bias, 15'b0};
    
    wire signed [33:0] conv_acc = mult_curr + mult_prev + bias_ext;

    // Saturation and scaling back to Q1.15
    reg signed [15:0] conv_sat;
    always @(*) begin
        if (conv_acc > 34'sd1073741823) // Max Q2.30 positive
            conv_sat = 16'sh7FFF;
        else if (conv_acc < -34'sd1073741824) // Min Q2.30 negative
            conv_sat = 16'sh8000;
        else
            conv_sat = conv_acc[30:15];
    end

    // 2. Activation: a = PReLU(z)
    wire signed [15:0] act_out;
    nam_prelu u_act (
        .clk(clk),
        .rst_n(rst_n),
        .in_data(conv_sat),
        .alpha(prelu_alpha),
        .out_data(act_out)
    );

    // 3. Projections: Residual & Skip
    wire signed [31:0] mult_res  = act_out * w_res;
    wire signed [31:0] mult_skip = act_out * w_skip;

    // Registered output stage
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            res_out  <= 16'sd0;
            skip_out <= 16'sd0;
        end else if (sample_tick) begin
            // Residual: x_next = x[n] + w_res * act
            res_out  <= in_sample + mult_res[30:15];
            // Skip: s = w_skip * act
            skip_out <= mult_skip[30:15];
        end
    end

endmodule
