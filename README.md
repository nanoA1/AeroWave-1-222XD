# AeroWave 1-222XD (1st Gen) & AMD-AVS Platform
**22nm Single-Die Hybrid Linux + Deterministic 16-Phase Real-Time Microprocessor Unit (MPU)**

![Process](https://shields.io)
![Transistors](https://shields.io)
![Package](https://shields.io)
![RTL](https://shields.io)

## Overview
**AeroWave 1-222XD** is a single-die, **~2.5W fanless** Hybrid MPU engineered to eliminate the inter-chip southbridge bottlenecks (`BCM2712 + RP1` PCIe bridge tax) of conventional single-board computers while uniting:
* **4× 64-Bit RISC-V (`RV64GCV`) Linux Application Cores** (`1.0 – 1.5 GHz`, `Sv39/Sv48` MMU, `RVV 1.0` Vector DSP)
* **2× 32-Bit RISC-V (`RV32IMACF`) Real-Time Arduino Cores** (`500 MHz`)
* **16-Phase (`1.000 ms/phase`) Hardware Sequencer + 20 kSPS (`50.00 µs`) 4× 16-Bit SAR ADC Capture Engine**
* **1.75 MiB On-Chip SRAM** (including `128 KB` True Dual-Port Ping-Pong Phase SRAM)
* **4K60 H.264/HEVC Hardware Video Decoder** + Dual HDMI 2.0 / MIPI DSI
* **PCIe 3.0 ×4 (`L0–L3`, 4.0 GB/s)** with dedicated Lane `L2` routing for interference-free **6 GHz Wi-Fi 6E (`5,925–6,425 MHz`)**
* **AMD-AVS (AeroWave Virtual System):** 3M-transistor hardware RP1 MMIO shim for plug-and-play Raspberry Pi & Arduino compatibility.

## Repository Structure
* `rtl/aerowave_1_222xd_top.sv` — Synthesizable SystemVerilog RTL (16-Phase Engine, Dual-Port Ping-Pong SRAM, AMD-AVS Virtual RP1 Shim, Top-Level Fabric)
* `tb/tb_aerowave_1_222xd_full.sv` — Self-checking testbench verified in Icarus Verilog (`-g2012`)
* `docs/pinout_540_fcbga.csv` — Complete JEDEC `24 × 24` (`17 × 17 mm`) 540-ball pin map
* `docs/ARCHITECTURE_REPORT.md` — Full silicon allocation, die area physics, and competitive analysis
