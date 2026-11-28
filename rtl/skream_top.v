// ============================================================================
// Project Skream - Neural Amp Modeler (NAM) A2 Hardware Accelerator
// Module: skream_top.v
// Description: Top-level SoC for the Skream Guitar Amplifier Hardware Engine.
//              - Receives guitar audio over I2S (ADC).
//              - Feeds samples into the NAM A2 Neural Amp Core.
//              - Implements true hardware bypass switch and gain boost.
//              - Transmits processed amp tone back over I2S (DAC).
// ============================================================================

`timescale 1ns / 1ps

module skream_top (
    input  wire                   clk,              // Master System Clock (e.g. 50 MHz)
    input  wire                   rst_n,            // Active-low Reset
    
    // I2S Audio Interface (connected to Audio Codec / ADC & DAC)
    input  wire                   i2s_bclk,         // Audio Bit Clock
    input  wire                   i2s_lrclk,        // Audio Left/Right Word Clock (48 kHz)
    input  wire                   i2s_sdata_in,     // Guitar input serial audio
    output wire                   i2s_sdata_out,    // Processed amp output serial audio
    
    // Control & Status Signals
    input  wire                   bypass_sw,        // High = True bypass (clean guitar pass-through)
    input  wire                   gain_boost,       // High = +6dB input overdrive boost
    output wire                   clip_led,         // High when amp output saturates/clips
    output reg                    heartbeat_led     // Blinks to show active DSP processing
);

    // 1. I2S Receiver
    wire signed [15:0] rx_left;
    wire signed [15:0] rx_right;
    wire               rx_sample_valid;

    i2s_rx u_i2s_rx (
        .clk(clk),
        .rst_n(rst_n),
        .i2s_bclk(i2s_bclk),
        .i2s_lrclk(i2s_lrclk),
        .i2s_sdata(i2s_sdata_in),
        .left_sample(rx_left),
        .right_sample(rx_right),
        .sample_valid(rx_sample_valid)
    );

    // 2. Input Pre-Conditioning & Gain Boost
    // Mono guitar is captured on rx_left
    reg signed [15:0] guitar_in;
    always @(*) begin
        if (gain_boost) begin
            // 2x gain (+6dB) with saturation check
            if (rx_left > 16'sh3FFF)
                guitar_in = 16'sh7FFF;
            else if (rx_left < -16'sh4000)
                guitar_in = 16'sh8000;
            else
                guitar_in = rx_left <<< 1;
        end else begin
            guitar_in = rx_left;
        end
    end

    // 3. Neural Amp Modeler Core (NAM A2 WaveNet Inference)
    wire signed [15:0] nam_sample_out;
    wire               nam_sample_out_valid;
    wire               nam_clip;

    nam_core u_nam_core (
        .clk(clk),
        .rst_n(rst_n),
        .sample_in_valid(rx_sample_valid),
        .sample_in(guitar_in),
        .sample_out_valid(nam_sample_out_valid),
        .sample_out(nam_sample_out),
        .clip_detect(nam_clip)
    );

    assign clip_led = nam_clip;

    // 4. Output Multiplexer (Bypass Switch)
    reg signed [15:0] tx_left;
    reg signed [15:0] tx_right;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_left  <= 16'sd0;
            tx_right <= 16'sd0;
        end else if (nam_sample_out_valid) begin
            if (bypass_sw) begin
                // Clean passthrough
                tx_left  <= rx_left;
                tx_right <= rx_left;
            end else begin
                // NAM Processed Amp Output (Stereo dual-mono)
                tx_left  <= nam_sample_out;
                tx_right <= nam_sample_out;
            end
        end
    end

    // 5. I2S Transmitter
    i2s_tx u_i2s_tx (
        .clk(clk),
        .rst_n(rst_n),
        .i2s_bclk(i2s_bclk),
        .i2s_lrclk(i2s_lrclk),
        .i2s_sdata(i2s_sdata_out),
        .left_sample(tx_left),
        .right_sample(tx_right)
    );

    // 6. Heartbeat LED Indicator (divides 48 kHz valid pulses to ~1 Hz blink)
    reg [15:0] pulse_counter;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pulse_counter <= 16'd0;
            heartbeat_led <= 1'b0;
        end else if (rx_sample_valid) begin
            if (pulse_counter == 16'd24000) begin // ~0.5s at 48kHz
                pulse_counter <= 16'd0;
                heartbeat_led <= ~heartbeat_led;
            end else begin
                pulse_counter <= pulse_counter + 1'b1;
            end
        end
    end

endmodule
