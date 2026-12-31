// ============================================================================
// Chip:        AeroWave 1-222XD (1st Gen) - 22nm Hybrid Linux + Real-Time MPU
// Package:     17 x 17 mm FCBGA-540 (0.2B / 200 Million Transistors)
// File:        aerowave_1_222xd_top.sv
// ============================================================================

`timescale 1ns / 1ps

module aerowave_1_222xd_phase_engine #(
    parameter integer CLK_FREQ_HZ       = 100_000_000,
    parameter integer TICKS_PER_SAMPLE  = 5_000,
    parameter integer SAMPLES_PER_PHASE = 20,
    parameter integer NUM_PHASES        = 16
)(
    input  wire        clk,
    input  wire        rst_n,

    input  wire        ctrl_enable,
    input  wire        ctrl_clear_irq,
    output reg         irq_phase_done,
    output reg  [3:0]  completed_phase,
    output reg  [3:0]  active_phase,
    output reg  [4:0]  sample_idx,
    output reg         ping_pong_bank,

    output reg  [15:0] phase_out_pins,

    output reg         adc_conv_start,
    input  wire        adc_data_valid,
    input  wire [15:0] adc_ch0_data,
    input  wire [15:0] adc_ch1_data,
    input  wire [15:0] adc_ch2_data,
    input  wire [15:0] adc_ch3_data,

    output reg         sram_wr_en,
    output reg  [10:0] sram_wr_addr,
    output reg  [63:0] sram_wr_data
);

    reg [15:0] tick_counter;
    wire       sample_tick = (tick_counter == (TICKS_PER_SAMPLE - 1));

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tick_counter   <= 16'd0;
            adc_conv_start <= 1'b0;
        end else if (!ctrl_enable) begin
            tick_counter   <= 16'd0;
            adc_conv_start <= 1'b0;
        end else begin
            if (sample_tick) begin
                tick_counter   <= 16'd0;
                adc_conv_start <= 1'b1;
            end else begin
                tick_counter   <= tick_counter + 16'd1;
                adc_conv_start <= 1'b0;
            end
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            active_phase    <= 4'd0;
            completed_phase <= 4'd0;
            sample_idx      <= 5'd0;
            ping_pong_bank  <= 1'b0;
            phase_out_pins  <= 16'h0001;
            irq_phase_done  <= 1'b0;
        end else begin
            if (ctrl_clear_irq)
                irq_phase_done <= 1'b0;

            if (!ctrl_enable) begin
                active_phase    <= 4'd0;
                completed_phase <= 4'd0;
                sample_idx      <= 5'd0;
                ping_pong_bank  <= 1'b0;
                phase_out_pins  <= 16'h0001;
            end else if (sample_tick) begin
                if (sample_idx == (SAMPLES_PER_PHASE - 1)) begin
                    sample_idx      <= 5'd0;
                    completed_phase <= active_phase;
                    irq_phase_done  <= 1'b1;

                    if (active_phase == (NUM_PHASES - 1)) begin
                        active_phase   <= 4'd0;
                        ping_pong_bank <= ~ping_pong_bank;
                        phase_out_pins <= 16'h0001;
                    end else begin
                        active_phase   <= active_phase + 4'd1;
                        phase_out_pins <= (16'h0001 << (active_phase + 4'd1));
                    end
                end else begin
                    sample_idx <= sample_idx + 5'd1;
                end
            end
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sram_wr_en   <= 1'b0;
            sram_wr_addr <= 11'd0;
            sram_wr_data <= 64'd0;
        end else if (ctrl_enable && adc_data_valid) begin
            sram_wr_en   <= 1'b1;
            sram_wr_addr <= {ping_pong_bank, active_phase, 1'b0, sample_idx};
            sram_wr_data <= {adc_ch3_data, adc_ch2_data, adc_ch1_data, adc_ch0_data};
        end else begin
            sram_wr_en   <= 1'b0;
        end
    end

endmodule

module aerowave_dual_port_sram (
    input  wire        clk,
    input  wire        wr_en,
    input  wire [10:0] wr_addr,
    input  wire [63:0] wr_data,
    input  wire        rd_en,
    input  wire [10:0] rd_addr,
    output reg  [63:0] rd_data
);
    reg [63:0] mem [0:2047];

    always @(posedge clk) begin
        if (wr_en)
            mem[wr_addr] <= wr_data;
        if (rd_en)
            rd_data <= mem[rd_addr];
    end
endmodule

module amd_avs_rp1_shim #(
    parameter logic [31:0] RP1_GPIO_BASE = 32'h400D_0000,
    parameter logic [31:0] RP1_SPI0_BASE = 32'h4005_0000,
    parameter logic [31:0] RP1_I2C0_BASE = 32'h4007_0000,
    parameter integer      NUM_GPIO      = 32
)(
    input  wire                clk,
    input  wire                rst_n,

    input  wire                mmio_valid,
    input  wire                mmio_we,
    input  wire [31:0]         mmio_addr,
    input  wire [31:0]         mmio_wdata,
    output reg  [31:0]         mmio_rdata,
    output reg                 mmio_ready,

    input  wire [NUM_GPIO-1:0] phase_engine_lock_mask,

    output reg  [NUM_GPIO-1:0] gpio_out_data,
    output reg  [NUM_GPIO-1:0] gpio_out_en,
    input  wire [NUM_GPIO-1:0] gpio_in_data,

    output reg                 spi0_tx_valid,
    output reg  [7:0]          spi0_tx_data,
    input  wire [7:0]          spi0_rx_data,
    input  wire                spi0_busy,

    output reg                 i2c0_start,
    output reg  [6:0]          i2c0_dev_addr,
    output reg  [7:0]          i2c0_tx_data,
    input  wire [7:0]          i2c0_rx_data,
    input  wire                i2c0_busy,

    output wire                avs_shim_active
);

    wire is_gpio_space = (mmio_addr[31:16] == RP1_GPIO_BASE[31:16]);
    wire is_spi0_space = (mmio_addr[31:16] == RP1_SPI0_BASE[31:16]);
    wire is_i2c0_space = (mmio_addr[31:16] == RP1_I2C0_BASE[31:16]);

    wire [1:0]  atomic_op  = mmio_addr[13:12];
    wire [11:0] reg_offset = mmio_addr[11:0];

    wire [NUM_GPIO-1:0] writable_mask = ~phase_engine_lock_mask;
    wire [NUM_GPIO-1:0] masked_wdata  = mmio_wdata & writable_mask;
    reg  [NUM_GPIO-1:0] gpio_alt_func_en;

    assign avs_shim_active = 1'b1;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mmio_rdata       <= 32'd0;
            mmio_ready       <= 1'b0;
            gpio_out_data    <= 32'd0;
            gpio_out_en      <= 32'd0;
            gpio_alt_func_en <= 32'd0;
            spi0_tx_valid    <= 1'b0;
            spi0_tx_data     <= 8'd0;
            i2c0_start       <= 1'b0;
            i2c0_dev_addr    <= 7'd0;
            i2c0_tx_data     <= 8'd0;
        end else begin
            spi0_tx_valid <= 1'b0;
            i2c0_start    <= 1'b0;
            mmio_ready    <= mmio_valid;

            if (mmio_valid && mmio_we) begin
                if (is_gpio_space) begin
                    case (reg_offset)
                        12'h000: begin
                            case (atomic_op)
                                2'b00: gpio_out_data <= (gpio_out_data & phase_engine_lock_mask) | masked_wdata;
                                2'b01: gpio_out_data <= gpio_out_data ^ masked_wdata;
                                2'b10: gpio_out_data <= gpio_out_data | masked_wdata;
                                2'b11: gpio_out_data <= gpio_out_data & ~masked_wdata;
                            endcase
                        end
                        12'h004: begin
                            case (atomic_op)
                                2'b00: gpio_out_en <= (gpio_out_en & phase_engine_lock_mask) | masked_wdata;
                                2'b01: gpio_out_en <= gpio_out_en ^ masked_wdata;
                                2'b10: gpio_out_en <= gpio_out_en | masked_wdata;
                                2'b11: gpio_out_en <= gpio_out_en & ~masked_wdata;
                            endcase
                        end
                        12'h008: gpio_alt_func_en <= (gpio_alt_func_en & phase_engine_lock_mask) | masked_wdata;
                        default: ;
                    endcase
                end else if (is_spi0_space && reg_offset == 12'h008 && !spi0_busy) begin
                    spi0_tx_data  <= mmio_wdata[7:0];
                    spi0_tx_valid <= 1'b1;
                end else if (is_i2c0_space) begin
                    if (reg_offset == 12'h004)
                        i2c0_dev_addr <= mmio_wdata[6:0];
                    else if (reg_offset == 12'h010 && !i2c0_busy) begin
                        i2c0_tx_data <= mmio_wdata[7:0];
                        i2c0_start   <= 1'b1;
                    end
                end
            end else if (mmio_valid && !mmio_we) begin
                if (is_gpio_space) begin
                    case (reg_offset)
                        12'h000: mmio_rdata <= gpio_out_data;
                        12'h004: mmio_rdata <= gpio_out_en;
                        12'h008: mmio_rdata <= gpio_alt_func_en;
                        12'h00C: mmio_rdata <= gpio_in_data;
                        12'h010: mmio_rdata <= phase_engine_lock_mask;
                        12'h0FC: mmio_rdata <= 32'h4156_5301;
                        default: mmio_rdata <= 32'd0;
                    endcase
                end else if (is_spi0_space) begin
                    mmio_rdata <= (reg_offset == 12'h008) ? {24'd0, spi0_rx_data} : {31'd0, spi0_busy};
                end else if (is_i2c0_space) begin
                    mmio_rdata <= (reg_offset == 12'h010) ? {24'd0, i2c0_rx_data} : {31'd0, i2c0_busy};
                end else begin
                    mmio_rdata <= 32'hDEAD_BEEF;
                end
            end
        end
    end

endmodule

module aerowave_1_222xd_top #(
    parameter integer TICKS_PER_SAMPLE = 5_000
)(
    input  wire        clk,
    input  wire        rst_n,

    input  wire        phase_ctrl_enable,
    input  wire        phase_ctrl_clear_irq,
    output wire        irq_phase_done,
    output wire [3:0]  completed_phase,
output wire        ping_pong_bank,
output wire [15:0] phase_out_pins,
output wire        adc_conv_start,
input  wire        adc_data_valid,
input  wire [15:0] adc_ch0_data,
input  wire [15:0] adc_ch1_data,
input  wire [15:0] adc_ch2_data,
input  wire [15:0] adc_ch3_data,
input  wire        cpu_sram_rd_en,
input  wire [10:0] cpu_sram_rd_addr,
output wire [63:0] cpu_sram_rd_data,
input  wire        cpu_mmio_valid,
input  wire        cpu_mmio_we,
input  wire [31:0] cpu_mmio_addr,
input  wire [31:0] cpu_mmio_wdata,
output wire [31:0] cpu_mmio_rdata,
output wire        cpu_mmio_ready,
output wire [31:0] arduino_gpio_out,
output wire [31:0] arduino_gpio_oe,
input  wire [31:0] arduino_gpio_in,
output wire        spi0_tx_valid,
output wire [7:0]  spi0_tx_data,
input  wire [7:0]  spi0_rx_data,
input  wire        spi0_busy,
output wire        i2c0_start,
output wire [6:0]  i2c0_dev_addr,
output wire [7:0]  i2c0_tx_data,
input  wire [7:0]  i2c0_rx_data,
input  wire        i2c0_busy
);
wire        sram_wr_en;
wire [10:0] sram_wr_addr;
wire [63:0] sram_wr_data;
wire [3:0]  active_phase;
wire [4:0]  sample_idx;
wire [31:0] phase_lock_mask = phase_ctrl_enable ? 32'h0000_FFFF : 32'h0000_0000;
aerowave_1_222xd_phase_engine #(
.TICKS_PER_SAMPLE(TICKS_PER_SAMPLE)
) u_phase_engine (
.clk             (clk),
.rst_n           (rst_n),
.ctrl_enable     (phase_ctrl_enable),
.ctrl_clear_irq  (phase_ctrl_clear_irq),
.irq_phase_done  (irq_phase_done),
.completed_phase (completed_phase),
.active_phase    (active_phase),
.sample_idx      (sample_idx),
.ping_pong_bank  (ping_pong_bank),
.phase_out_pins  (phase_out_pins),
.adc_conv_start  (adc_conv_start),
.adc_data_valid  (adc_data_valid),
.adc_ch0_data    (adc_ch0_data),
.adc_ch1_data    (adc_ch1_data),
.adc_ch2_data    (adc_ch2_data),
.adc_ch3_data    (adc_ch3_data),
.sram_wr_en      (sram_wr_en),
.sram_wr_addr    (sram_wr_addr),
.sram_wr_data    (sram_wr_data)
);
aerowave_dual_port_sram u_phase_sram (
.clk     (clk),
.wr_en   (sram_wr_en),
.wr_addr (sram_wr_addr),
.wr_data (sram_wr_data),
.rd_en   (cpu_sram_rd_en),
.rd_addr (cpu_sram_rd_addr),
.rd_data (cpu_sram_rd_data)
);
amd_avs_rp1_shim u_avs_shim (
.clk                    (clk),
.rst_n                  (rst_n),
.mmio_valid             (cpu_mmio_valid),
.mmio_we                (cpu_mmio_we),
.mmio_addr              (cpu_mmio_addr),
.mmio_wdata             (cpu_mmio_wdata),
.mmio_rdata             (cpu_mmio_rdata),
.mmio_ready             (cpu_mmio_ready),
.phase_engine_lock_mask (phase_lock_mask),
.gpio_out_data          (arduino_gpio_out),
.gpio_out_en            (arduino_gpio_oe),
.gpio_in_data           (arduino_gpio_in),
.spi0_tx_valid          (spi0_tx_valid),
.spi0_tx_data           (spi0_tx_data),
.spi0_rx_data           (spi0_rx_data),
.spi0_busy              (spi0_busy),
.i2c0_start             (i2c0_start),
.i2c0_dev_addr          (i2c0_dev_addr),
.i2c0_tx_data           (i2c0_tx_data),
.i2c0_rx_data           (i2c0_rx_data),
.i2c0_busy              (i2c0_busy),
.avs_shim_active        ()
);
endmodule
