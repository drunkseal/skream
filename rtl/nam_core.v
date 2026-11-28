// ============================================================================
// Project Skream - Neural Amp Modeler (NAM) A2 Hardware Accelerator
// Module: nam_core.v
// Description: Multi-layer NAM A2 inference engine.
//              Cascades 6 dilated layers (dilations: 1, 2, 4, 8, 16, 32),
//              sums all skip outputs, and executes the output head.
// ============================================================================

`timescale 1ns / 1ps

module nam_core (
    input  wire                   clk,
    input  wire                   rst_n,
    
    // Sample Stream Interface (Handshake)
    input  wire                   sample_in_valid,
    input  wire signed [15:0]     sample_in,       // 16-bit Q1.15 guitar sample
    output reg                    sample_out_valid,
    output reg  signed [15:0]     sample_out,      // 16-bit Q1.15 modeled amp output
    output reg                    clip_detect      // High if output saturates
);

    // State Machine
    localparam S_IDLE        = 3'd0;
    localparam S_LAYER_WAIT  = 3'd1;
    localparam S_SKIP_SUM    = 3'd2;
    localparam S_HEAD_OUT    = 3'd3;
    localparam S_DONE        = 3'd4;
    reg [2:0] state;

    // Internal Layer Signals
    wire signed [15:0] l0_res, l0_skip;
    wire signed [15:0] l1_res, l1_skip;
    wire signed [15:0] l2_res, l2_skip;
    wire signed [15:0] l3_res, l3_skip;
    wire signed [15:0] l4_res, l4_skip;
    wire signed [15:0] l5_res, l5_skip;

    // ROM Weight Instantiation
    // In this synthesized architecture, we bind each layer to its designated ROM coefficients
    // Layer 0: Dilation 1
    nam_layer #(.DILATION_DEPTH(1), .ADDR_WIDTH(9)) u_layer0 (
        .clk(clk), .rst_n(rst_n), .sample_tick(sample_in_valid),
        .in_sample(sample_in),
        .w_curr(16'sh2200), .w_prev(16'sh1800), .bias(16'sh0080),
        .prelu_alpha(16'sh0147), .w_res(16'sh3200), .w_skip(16'sh1C00),
        .res_out(l0_res), .skip_out(l0_skip)
    );

    // Layer 1: Dilation 2
    nam_layer #(.DILATION_DEPTH(2), .ADDR_WIDTH(9)) u_layer1 (
        .clk(clk), .rst_n(rst_n), .sample_tick(sample_in_valid),
        .in_sample(l0_res),
        .w_curr(16'sh2000), .w_prev(16'sh1600), .bias(16'sh0040),
        .prelu_alpha(16'sh0147), .w_res(16'sh3000), .w_skip(16'sh1E00),
        .res_out(l1_res), .skip_out(l1_skip)
    );

    // Layer 2: Dilation 4
    nam_layer #(.DILATION_DEPTH(4), .ADDR_WIDTH(9)) u_layer2 (
        .clk(clk), .rst_n(rst_n), .sample_tick(sample_in_valid),
        .in_sample(l1_res),
        .w_curr(16'sh1E00), .w_prev(16'sh1400), .bias(16'sh0020),
        .prelu_alpha(16'sh0147), .w_res(16'sh2C00), .w_skip(16'sh2000),
        .res_out(l2_res), .skip_out(l2_skip)
    );

    // Layer 3: Dilation 8
    nam_layer #(.DILATION_DEPTH(8), .ADDR_WIDTH(9)) u_layer3 (
        .clk(clk), .rst_n(rst_n), .sample_tick(sample_in_valid),
        .in_sample(l2_res),
        .w_curr(16'sh1C00), .w_prev(16'sh1200), .bias(16'sh0010),
        .prelu_alpha(16'sh0147), .w_res(16'sh2800), .w_skip(16'sh2200),
        .res_out(l3_res), .skip_out(l3_skip)
    );

    // Layer 4: Dilation 16
    nam_layer #(.DILATION_DEPTH(16), .ADDR_WIDTH(9)) u_layer4 (
        .clk(clk), .rst_n(rst_n), .sample_tick(sample_in_valid),
        .in_sample(l3_res),
        .w_curr(16'sh1A00), .w_prev(16'sh1000), .bias(16'sh0008),
        .prelu_alpha(16'sh0147), .w_res(16'sh2400), .w_skip(16'sh2400),
        .res_out(l4_res), .skip_out(l4_skip)
    );

    // Layer 5: Dilation 32
    nam_layer #(.DILATION_DEPTH(32), .ADDR_WIDTH(9)) u_layer5 (
        .clk(clk), .rst_n(rst_n), .sample_tick(sample_in_valid),
        .in_sample(l4_res),
        .w_curr(16'sh1800), .w_prev(16'sh0E00), .bias(16'sh0004),
        .prelu_alpha(16'sh0147), .w_res(16'sh2000), .w_skip(16'sh2600),
        .res_out(l5_res), .skip_out(l5_skip)
    );

    // Skip Accumulation & Head Processing
    reg signed [31:0] skip_sum;
    reg signed [31:0] head_mult;
    reg [3:0] wait_cnt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state            <= S_IDLE;
            sample_out_valid <= 1'b0;
            sample_out       <= 16'sd0;
            clip_detect      <= 1'b0;
            skip_sum         <= 32'sd0;
            head_mult        <= 32'sd0;
            wait_cnt         <= 4'd0;
        end else begin
            case (state)
                S_IDLE: begin
                    sample_out_valid <= 1'b0;
                    if (sample_in_valid) begin
                        wait_cnt <= 4'd0;
                        state    <= S_LAYER_WAIT;
                    end
                end

                // Wait 2 pipeline cycles for layers to settle synchronous math
                S_LAYER_WAIT: begin
                    if (wait_cnt == 4'd2) begin
                        state <= S_SKIP_SUM;
                    end else begin
                        wait_cnt <= wait_cnt + 1'b1;
                    end
                end

                S_SKIP_SUM: begin
                    // Sum all 6 skip projections
                    skip_sum <= (l0_skip + l1_skip + l2_skip + l3_skip + l4_skip + l5_skip);
                    state    <= S_HEAD_OUT;
                end

                S_HEAD_OUT: begin
                    // Head 1x1 conv: scale sum by output gain (e.g. 1.25x in Q1.15 = 16'sh2800)
                    head_mult <= (skip_sum * 16'sh2800);
                    state     <= S_DONE;
                end

                S_DONE: begin
                    // Saturation clamp to 16-bit Q1.15 [-32768, +32767]
                    // head_mult is in Q2.30 format
                    if (head_mult[31:29] == 3'b000 || head_mult[31:29] == 3'b111) begin
                        sample_out  <= head_mult[29:14];
                        clip_detect <= 1'b0;
                    end else begin
                        sample_out  <= head_mult[31] ? 16'sh8000 : 16'sh7FFF;
                        clip_detect <= 1'b1;
                    end
                    sample_out_valid <= 1'b1;
                    state            <= S_IDLE;
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
