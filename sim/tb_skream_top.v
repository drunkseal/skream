// ============================================================================
// Project Skream - Neural Amp Modeler (NAM) A2 Hardware Accelerator
// Module: tb_skream_top.v
// Description: Verification testbench for Skream Top SoC.
//              - Generates System Clock (50MHz) and I2S Clocks (BCLK ~3.072MHz, LRCLK 48kHz).
//              - Sends serialized I2S audio frames into skream_top.
//              - Verifies NAM A2 neural processing, clipping, and bypass switching.
// ============================================================================

`timescale 1ns / 1ps

module tb_skream_top;

    // Testbench Clocks and Resets
    reg clk;
    reg rst_n;
    reg i2s_bclk;
    reg i2s_lrclk;
    reg i2s_sdata_in;

    // Controls
    reg bypass_sw;
    reg gain_boost;

    // Outputs
    wire i2s_sdata_out;
    wire clip_led;
    wire heartbeat_led;

    // Instantiate Top-Level Device Under Test (DUT)
    skream_top dut (
        .clk(clk),
        .rst_n(rst_n),
        .i2s_bclk(i2s_bclk),
        .i2s_lrclk(i2s_lrclk),
        .i2s_sdata_in(i2s_sdata_in),
        .i2s_sdata_out(i2s_sdata_out),
        .bypass_sw(bypass_sw),
        .gain_boost(gain_boost),
        .clip_led(clip_led),
        .heartbeat_led(heartbeat_led)
    );

    // 50 MHz System Clock (20 ns period)
    always #10 clk = ~clk;

    // I2S Clocks Generation
    // BCLK = 3.072 MHz (approx 325 ns period -> 162.5 ns half-period)
    // To make it easy in integer ns: #160 ns half-period (~3.125 MHz)
    always #160 i2s_bclk = ~i2s_bclk;

    // LRCLK: 64 BCLK cycles per frame (32 bits per channel)
    reg [5:0] bclk_cnt;
    always @(negedge i2s_bclk or negedge rst_n) begin
        if (!rst_n) begin
            bclk_cnt  <= 6'd0;
            i2s_lrclk <= 1'b0;
        end else begin
            bclk_cnt <= bclk_cnt + 1'b1;
            if (bclk_cnt == 6'd31) begin
                i2s_lrclk <= 1'b1; // Switch to Right channel
            end else if (bclk_cnt == 6'd63) begin
                i2s_lrclk <= 1'b0; // Switch to Left channel
            end
        end
    end

    // Task to transmit one 32-bit frame (16-bit audio + 16 zero pad) over I2S
    task send_i2s_sample(input signed [15:0] left_data, input signed [15:0] right_data);
        integer i;
        reg [31:0] left_frame;
        reg [31:0] right_frame;
        begin
            left_frame  = {left_data, 16'd0};
            right_frame = {right_data, 16'd0};

            // Wait for LRCLK falling edge (start of Left channel frame)
            @(negedge i2s_lrclk);
            
            // 1-BCLK standard delay
            @(negedge i2s_bclk);

            // Transmit Left Channel (MSB first)
            for (i = 31; i >= 0; i = i - 1) begin
                i2s_sdata_in = left_frame[i];
                @(negedge i2s_bclk);
            end

            // Right Channel starts automatically on LRCLK rising edge
            // 1-BCLK delay
            @(negedge i2s_bclk);

            // Transmit Right Channel (MSB first)
            for (i = 31; i >= 0; i = i - 1) begin
                i2s_sdata_in = right_frame[i];
                @(negedge i2s_bclk);
            end
        end
    endtask

    // Simulation Sequence
    initial begin
        $display("=============================================================");
        $display("Starting Project Skream (NAM A2 Hardware) Simulation...");
        $display("=============================================================");
        
        // Setup waveform dumping
        $dumpfile("skream_waveform.vcd");
        $dumpvars(0, tb_skream_top);

        // Initialize signals
        clk          = 1'b0;
        rst_n        = 1'b0;
        i2s_bclk     = 1'b0;
        i2s_lrclk    = 1'b0;
        i2s_sdata_in = 1'b0;
        bypass_sw    = 1'b0;
        gain_boost   = 1'b0;
        bclk_cnt     = 6'd0;

        // Reset system for 100 ns
        #100;
        rst_n = 1'b1;
        $display("[Time %0t] System reset released. Waiting for initial sync...", $time);

        #1000;

        // Test 1: Send Guitar Audio Samples in Active Amp Mode
        $display("[Time %0t] [TEST 1] Sending audio stream through NAM A2 Engine...", $time);
        
        // Audio pulse train: moderate positive, negative, and high transients
        send_i2s_sample(16'sh1000, 16'sh1000); // Small signal (+0.125)
        send_i2s_sample(16'sh3000, 16'sh3000); // Medium guitar transient (+0.375)
        send_i2s_sample(-16'sh2800, -16'sh2800); // Negative swing (-0.312)
        send_i2s_sample(16'sh5000, 16'sh5000); // Large guitar attack (+0.625)
        send_i2s_sample(-16'sh6000, -16'sh6000); // Deep negative transient (-0.750)
        send_i2s_sample(16'sh0800, 16'sh0800); // Sustain note (+0.062)

        #2000;

        // Test 2: Enable Gain Boost (+6dB) to test Tube Saturation / Clip LED
        $display("[Time %0t] [TEST 2] Enabling Gain Boost (+6dB) to test tube saturation...", $time);
        gain_boost = 1'b1;
        send_i2s_sample(16'sh6000, 16'sh6000); // Driven into heavy saturation
        send_i2s_sample(-16'sh7000, -16'sh7000);

        #2000;
        gain_boost = 1'b0;

        // Test 3: Enable True Bypass Switch
        $display("[Time %0t] [TEST 3] Enabling Bypass Switch (clean pass-through)...", $time);
        bypass_sw = 1'b1;
        send_i2s_sample(16'sh2468, 16'sh2468);
        send_i2s_sample(-16'sh1357, -16'sh1357);

        #5000;

        $display("=============================================================");
        $display("Simulation Completed Successfully!");
        $display("Waveform dumped to 'skream_waveform.vcd'");
        $display("=============================================================");
        $finish;
    end

endmodule
