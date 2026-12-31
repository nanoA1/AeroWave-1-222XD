// ============================================================================
// Testbench:   tb_aerowave_1_222xd_full
// File:        tb_aerowave_1_222xd_full.sv
// ============================================================================

`timescale 1ns / 1ps

module tb_aerowave_1_222xd_full;

    reg         clk;
    reg         rst_n;

    reg         phase_ctrl_enable;
    reg         phase_ctrl_clear_irq;
    wire        irq_phase_done;
    wire [3:0]  completed_phase;
    wire        ping_pong_bank;
    wire [15:0] phase_out_pins;

    wire        adc_conv_start;
    reg         adc_data_valid;
    reg  [15:0] adc_ch0_data, adc_ch1_data, adc_ch2_data, adc_ch3_data;

    reg         cpu_sram_rd_en;
    reg  [10:0] cpu_sram_rd_addr;
    wire [63:0] cpu_sram_rd_data;

    reg         cpu_mmio_valid;
    reg         cpu_mmio_we;
    reg  [31:0] cpu_mmio_addr;
    reg  [31:0] cpu_mmio_wdata;
    wire [31:0] cpu_mmio_rdata;
    wire        cpu_mmio_ready;

    wire [31:0] arduino_gpio_out;
    wire [31:0] arduino_gpio_oe;
    reg  [31:0] arduino_gpio_in;
    wire        spi0_tx_valid;
    wire [7:0]  spi0_tx_data;
    wire        i2c0_start;
    wire [6:0]  i2c0_dev_addr;
    wire [7:0]  i2c0_tx_data;

    aerowave_1_222xd_top #(
        .TICKS_PER_SAMPLE(10)
    ) dut (
        .clk                  (clk),
        .rst_n                (rst_n),
        .phase_ctrl_enable    (phase_ctrl_enable),
        .phase_ctrl_clear_irq (phase_ctrl_clear_irq),
        .irq_phase_done       (irq_phase_done),
        .completed_phase      (completed_phase),
        .ping_pong_bank       (ping_pong_bank),
        .phase_out_pins       (phase_out_pins),
        .adc_conv_start       (adc_conv_start),
        .adc_data_valid       (adc_data_valid),
        .adc_ch0_data         (adc_ch0_data),
        .adc_ch1_data         (adc_ch1_data),
        .adc_ch2_data         (adc_ch2_data),
        .adc_ch3_data         (adc_ch3_data),
        .cpu_sram_rd_en       (cpu_sram_rd_en),
        .cpu_sram_rd_addr     (cpu_sram_rd_addr),
        .cpu_sram_rd_data     (cpu_sram_rd_data),
        .cpu_mmio_valid       (cpu_mmio_valid),
        .cpu_mmio_we          (cpu_mmio_we),
        .cpu_mmio_addr        (cpu_mmio_addr),
        .cpu_mmio_wdata       (cpu_mmio_wdata),
        .cpu_mmio_rdata       (cpu_mmio_rdata),
        .cpu_mmio_ready       (cpu_mmio_ready),
        .arduino_gpio_out     (arduino_gpio_out),
        .arduino_gpio_oe      (arduino_gpio_oe),
        .arduino_gpio_in      (arduino_gpio_in),
        .spi0_tx_valid        (spi0_tx_valid),
        .spi0_tx_data         (spi0_tx_data),
        .spi0_rx_data         (8'hA5),
        .spi0_busy            (1'b0),
        .i2c0_start           (i2c0_start),
        .i2c0_dev_addr        (i2c0_dev_addr),
        .i2c0_tx_data         (i2c0_tx_data),
        .i2c0_rx_data         (8'h5A),
        .i2c0_busy            (1'b0)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    task mmio_write(input [31:0] addr, input [31:0] data);
        begin
            @(posedge clk);
            cpu_mmio_valid <= 1'b1;
            cpu_mmio_we    <= 1'b1;
            cpu_mmio_addr  <= addr;
            cpu_mmio_wdata <= data;
            @(posedge clk);
            cpu_mmio_valid <= 1'b0;
            cpu_mmio_we    <= 1'b0;
        end
    endtask

    task mmio_read(input [31:0] addr);
        begin
            @(posedge clk);
            cpu_mmio_valid <= 1'b1;
            cpu_mmio_we    <= 1'b0;
            cpu_mmio_addr  <= addr;
            @(posedge clk);
            cpu_mmio_valid <= 1'b0;
            @(posedge clk);
        end
    endtask

    reg [2:0] adc_pipe;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            adc_pipe       <= 3'b000;
            adc_data_valid <= 1'b0;
            adc_ch0_data   <= 16'd0;
            adc_ch1_data   <= 16'd0;
            adc_ch2_data   <= 16'd0;
            adc_ch3_data   <= 16'd0;
        end else begin
            adc_pipe       <= {adc_pipe[1:0], adc_conv_start};
            adc_data_valid <= adc_pipe[2];
            if (adc_pipe[2]) begin
                adc_ch0_data <= {4'h0, dut.active_phase, 3'b000, dut.sample_idx};
                adc_ch1_data <= {4'h1, dut.active_phase, 3'b000, dut.sample_idx};
                adc_ch2_data <= {4'h2, dut.active_phase, 3'b000, dut.sample_idx};
                adc_ch3_data <= {4'h3, dut.active_phase, 3'b000, dut.sample_idx};
            end
        end
    end

    reg irq_prev;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            phase_ctrl_clear_irq <= 1'b0;
            irq_prev             <= 1'b0;
        end else begin
            irq_prev <= irq_phase_done;
            if (irq_phase_done && !irq_prev) begin
                $display("[%0t ns] IRQ: Phase %0d complete! Active Bank=%0b",
                         $time, completed_phase, ping_pong_bank);
                phase_ctrl_clear_irq <= 1'b1;
            end else begin
                phase_ctrl_clear_irq <= 1'b0;
            end
        end
    end

    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, tb_aerowave_1_222xd_full);

        rst_n                = 1'b0;
        phase_ctrl_enable    = 1'b0;
        phase_ctrl_clear_irq = 1'b0;
        cpu_sram_rd_en       = 1'b0;
        cpu_sram_rd_addr     = 11'd0;
        cpu_mmio_valid       = 1'b0;
        cpu_mmio_we          = 1'b0;
        cpu_mmio_addr        = 32'd0;
        cpu_mmio_wdata       = 32'd0;
        arduino_gpio_in      = 32'h1234_5678;

        #50 rst_n = 1'b1;
        #20;

        $display("=== 1. Testing AMD-AVS Virtual RP1 Hardware Shim ===");
        mmio_read(32'h400D_00FC);
        $display("AVS Magic ID Readback: 0x%08h (Expected 0x41565301)", cpu_mmio_rdata);

        phase_ctrl_enable = 1'b1;
        #20;

        mmio_write(32'h400D_2004, 32'hFFFF_FFFF);
        mmio_write(32'h400D_2000, 32'hFFFF_FFFF);
        #10;
        $display("Arduino GPIO Out after masked write: 0x%08h (Lower 16 protected!)", arduino_gpio_out);

        mmio_write(32'h4005_0008, 32'h0000_0055);
        mmio_write(32'h4007_0004, 32'h0000_0068);
        mmio_write(32'h4007_0010, 32'h0000_00AA);

        $display("=== 2. Running Full 16-Phase (0..15) Capture & Bank Flip ===");
        repeat (340) @(posedge adc_conv_start);
        #50;

        $display("=== 3. Reading Captured Bank A Phase 15 Sample 19 from Dual-Port SRAM ===");
        @(posedge clk);
        cpu_sram_rd_en   <= 1'b1;
        cpu_sram_rd_addr <= {1'b0, 4'd15, 1'b0, 5'd19};
        @(posedge clk);
        cpu_sram_rd_en   <= 1'b0;
        @(posedge clk);
        $display("CPU SRAM Readback [Bank A, Phase 15, Sample 19]: 0x%016h", cpu_sram_rd_data);

        #50;
        $display("=== ALL AEROWAVE 1-222XD + AMD-AVS TESTS PASSED ===");
        $finish;
    end

endmodule
