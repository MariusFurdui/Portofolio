# IEEE 754 Floating-Point Unit on FPGA (Zynq / Zybo Z7-10)

**🌐 Language:** **English** · [Română](README.ro.md)

> Full technical documentation (in Romanian): [`docs/Documentatie.pdf`](docs/Documentatie.pdf).

A single-precision (32-bit) **IEEE 754 floating-point unit written in VHDL** and placed in the
programmable logic (PL) of a **Zynq-7000** SoC on the Digilent Zybo Z7-10 board. It performs
**addition, subtraction, multiplication and division** with full normalization, **all four IEEE 754
rounding modes** using Guard/Round/Sticky bits, and special-case handling (±0, ±∞, NaN, divide-by-zero,
overflow, underflow). The ARM Cortex-A9 drives it through AXI GPIO, and a bare-metal C application
checks every result **bit-for-bit against the ARM's own hardware FPU**.

*Project for the **Computer Systems Structure** course (Structura Sistemelor de Calcul), Technical University of Cluj-Napoca, Faculty of Automation and Computer Science, 2026.*

<p align="center"><img src="media/architecture.png" alt="System architecture: the ARM processing system writes operands and control through AXI GPIO to fpu_core in the FPGA and reads back the result and status flags" width="820"></p>

## Results at a glance

| | |
|---|---|
| **Simulation** | 42 directed testbench cases — **0 errors** |
| **On the board** | 12 directed tests (all rounding modes and flags) — all correct |
| **Random verification** | **16 000** random operations vs. the ARM FPU (4 ops × 4 rounding modes) — **0 differences** |
| **Area** | core: 776 LUTs, 283 flip-flops, 2 DSP blocks (whole design: 9.5 % LUTs) |
| **Timing** | 50 MHz, WNS +8.374 ns (≈ 86 MHz max) |
| **Latency** | add 6 cycles (120 ns), mul 5 cycles (100 ns), div ≈ 32 cycles (640 ns), special cases 2 cycles |

## Design

### Finite-state machine

<p align="center"><img src="media/fsm.png" alt="fpu_core state machine: IDLE, ALIGN, EXECUTE, DIVIDE, NORMALIZE, ROUND, DONE" width="780"></p>

| State | Role |
|---|---|
| `IDLE` | waits for `start`, latches operands, resolves special cases directly |
| `ALIGN` | aligns mantissas for add/sub, keeping the G, R, S bits |
| `EXECUTE` | adds/subtracts mantissas, multiplies them in **DSP blocks**, or prepares the division |
| `DIVIDE` | restoring division, one quotient bit per cycle (27 cycles) |
| `NORMALIZE` | **leading-zero detector (LZD)** + shifter: normalizes in a single cycle |
| `ROUND` | applies the rounding mode, checks overflow/underflow, writes the result |
| `DONE` | raises `ready` and waits for the processor to drop `start` |

All operations leave their raw result in the same 48-bit register, so normalization and rounding are shared.

### Rounding modes

| Mode | Rule | Increment the mantissa when |
|---|---|---|
| RNE (default) | to nearest, ties to even | `G · (R + S + LSB)` |
| RTZ | toward zero (truncate) | never |
| RUP | toward +∞ | positive and `(G + R + S)` |
| RDN | toward −∞ | negative and `(G + R + S)` |

### Processor interface (AXI GPIO)

| Register | Direction | Content |
|---|---|---|
| `axi_gpio_a`, `axi_gpio_b` | ARM → FPGA | operands A and B (32 bits) |
| `axi_gpio_ctrl` | ARM → FPGA | `start` (bit 0), operation (bits 2..1: ADD/SUB/MUL/DIV), rounding (bits 4..3: RNE/RTZ/RUP/RDN) |
| `axi_gpio_result` | FPGA → ARM | result (32 bits) |
| `axi_gpio_status` | FPGA → ARM | `ready` (bit 0) and NaN / div-by-zero / overflow / underflow flags (bits 1–4) |

<p align="center"><img src="media/block-design.png" alt="Vivado block design with the Zynq processing system, five AXI GPIO blocks and fpu_core" width="820"></p>

### Design choices

| Problem | Options | Choice |
|---|---|---|
| Core structure | combinational / pipelined / FSM | **FSM** — simple and easy to drive from software |
| Division | combinational / iterative | **iterative, 1 bit per cycle** — small area |
| Normalization | shift 1 bit per cycle / LZD | **LZD** — one cycle regardless of the result |
| Denormals | full support / flush-to-zero | **flush-to-zero** — much simpler |
| Link to the CPU | custom AXI IP / AXI GPIO | **AXI GPIO** — easy to configure and test |

## Verification

| Testbench in Vivado — 42 tests, 0 errors | Random test on the board — 16 000 ops, 0 differences |
|:---:|:---:|
| <img src="media/simulation.png" width="420"> | <img src="media/random-test.png" width="420"> |

Directed tests on the board include `22 / 7 = 0x40492492`, `1 / 3` in RNE/RTZ/RUP (`…AB` / `…AA` / `…AB`), `−1 / 3` in RDN, `5 / 0 → +∞` (div-by-zero), `0 / 0 → NaN`, `10³⁸ × 10¹⁰ → +∞` (overflow) and `10⁻³⁰ / 10¹⁰ → 0` (underflow).

### Hardware vs. software timing

<p align="center"><img src="media/timing.png" alt="Average time per operation: custom FPU through AXI GPIO about 3 µs vs. ARM FPU about 65 ns" width="620"></p>

| Operation | Custom FPU (via AXI GPIO) | ARM FPU |
|---|:---:|:---:|
| ADD / SUB / MUL | 3060 ns | 63–68 ns |
| DIV | 3510 ns | 63 ns |

One AXI GPIO read takes 420 ns and a write 450 ns; an operation needs 4 writes and 3 reads = **3060 ns, exactly the measured time**. So almost all the time is communication — the core itself computes in 100–120 ns (640 ns for division). A custom AXI IP or DMA would remove most of that overhead.

## Running it

Tools: **AMD Vivado 2024.1**, **AMD Vitis 2024.1**, Digilent Zybo Z7-10, a serial terminal at 115200 baud.

1. In Vivado, add [`fpu_core.vhd`](hw/fpu_hardware/fpu_hardware.srcs/sources_1/new/fpu_core.vhd), the testbench, [`constraints.xdc`](hw/fpu_hardware/fpu_hardware.srcs/constrs_1/new/constraints.xdc) and the block design, generate the bitstream and export the XSA — or use the exported [`design_1_wrapper.xsa`](hw/fpu_hardware/design_1_wrapper.xsa) directly.
2. In Vitis, create a platform from the `.xsa` and an application with [`sw/fpu_test_app/src/main.c`](sw/fpu_test_app/src/main.c).
3. Open the serial terminal and run the application on the board: it prints the directed tests, the random comparison and the timing benchmark.

## Lessons learned

- The program lowered `start` before reading `ready`, causing time-outs — fixed by holding `start` until `ready`.
- The RUP/RDN constants were swapped between C and VHDL.
- The first underflow test used 10⁻³⁸, a denormal that was flushed to zero on input — replaced with 10⁻³⁰ / 10¹⁰.

**Future work:** custom AXI interface or DMA (fewer bus accesses per operation), pipelined core, denormal support, double precision.

## Repository structure

```
├── hw/fpu_hardware/
│   ├── fpu_hardware.srcs/sources_1/new/fpu_core.vhd    # the FPU core
│   ├── fpu_hardware.srcs/sim_1/new/fpu_core_tb.vhd     # 42-case testbench
│   ├── fpu_hardware.srcs/constrs_1/new/constraints.xdc
│   ├── fpu_hardware.srcs/sources_1/bd/design_1/design_1.bd
│   └── design_1_wrapper.xsa                            # exported hardware
├── sw/fpu_test_app/src/main.c                          # ARM test & benchmark app
├── docs/          # final report (PDF/DOCX), requirements analysis, roadmap
└── media/         # figures used in this README
```

## Author

**Marius Furdui** — Computer Science student, Technical University of Cluj-Napoca
