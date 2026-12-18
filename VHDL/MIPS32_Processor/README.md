# MIPS32 Processor in VHDL: Single-Cycle and 5-Stage Pipeline

**🌐 Language:** **English** · [Română](README.ro.md)

> Full documentation (in Romanian): [single-cycle](docs/Documentatie-MIPS-ciclu-unic.pdf) · [pipeline](docs/Documentatie-MIPS-pipeline.pdf).

Two implementations of a **32-bit MIPS processor written in VHDL** and run on a **Digilent Nexys A7** FPGA board:

| | [Single-cycle](single-cycle/src) | [5-stage pipeline](pipeline/src) |
|---|---|---|
| Datapath | IFetch → ID → EX → MEM → WB in one clock cycle | IF / ID / EX / MEM / WB stages separated by 4 pipeline registers |
| Test program | counts the odd, positive elements of an array | the same task: counts elements that are positive **and** odd |
| Result | `2`, written to `RAM[0]` | `3`, written to `RAM[0]`; the program stops at `PC = 0x7C` |

On the board, a debounced button (MPG) steps the processor one instruction at a time, and the switches pick which internal value the 7-segment display shows (instruction, PC+4, RD1, RD2, immediate, ALU result, memory data, write-back data).

*Project for the **Computer Architecture** course (Arhitectura Calculatoarelor), Technical University of Cluj-Napoca, Faculty of Automation and Computer Science, 2026.*

## Instruction set

| Type | Instructions |
|---|---|
| R-type | `add`, `sub`, `and`, `or`, `xor`, `slt`, `sll`, `srl` |
| I-type | `addi`, `andi`, `lw`, `sw`, `beq`, `bne` |
| J-type | `j` |

The control unit ([`UC.vhd`](single-cycle/src/UC.vhd)) generates `RegDst`, `ExtOp`, `ALUSrc`, `Branch`, `Jump`, `MemWrite`, `MemtoReg`, `RegWrite` and `ALUOp`; the full control-signal table is in the documentation.

## Single-cycle processor

<p align="center"><img src="media/single-cycle-rtl.png" alt="Vivado RTL schematic of the single-cycle MIPS processor" width="820"></p>

| Unit | Role |
|---|---|
| `IFetch` | instruction ROM, PC register, PC+4, branch/jump address selection |
| `ID` | 32 × 32-bit register file, sign/zero extension of the immediate |
| `EX` | ALU and branch address `PC+4 + (imm << 2)` |
| `MEM` | 64 × 32-bit data RAM |
| `UC` | control unit |
| `MPG`, `SSD` | button debouncer and 7-segment display driver |

Execution trace of the test program, verified step by step on the board:

<p align="center"><img src="media/single-cycle-trace.png" alt="Execution trace: for each instruction, the values of PC+4, RD1, RD2, the immediate, ALU result, memory data and write-back data" width="900"></p>

## 5-stage pipeline processor

<p align="center"><img src="media/pipeline-diagram.png" alt="Pipeline diagram: instructions flowing through IF, ID, EX, MEM and WB over clock cycles C1 to C15" width="900"></p>

The stages are separated by four pipeline registers:

| Register | Width | Content |
|---|:---:|---|
| IF/ID | 64 bits | instruction, PC+4 |
| ID/EX | 147 bits | 9 control signals, PC+4, RD1, RD2, extended immediate, rt, rd |
| EX/MEM | 106 bits | 5 control signals, branch address, Zero, ALU result, RD2, write register |
| MEM/WB | 71 bits | 2 control signals, memory data, ALU result, write register |

<p align="center"><img src="media/pipeline-registers.png" alt="Bit layout of the IF/ID, ID/EX, EX/MEM and MEM/WB pipeline registers" width="820"></p>

### Hazard handling

| Hazard | Solution |
|---|---|
| **Structural** (register file read and write in the same cycle) | the register file is written on the **falling edge** of the clock, so a value written in WB can be read in ID in the same cycle with no penalty |
| **Data** (e.g. load-use) | `NoOP` instructions are placed in the program after the producing instruction (software scheduling) |
| **Control** (branches and jumps) | the IF/ID and ID/EX registers are **flushed** when a branch is taken or a jump is decoded, plus delay slots in the program |

## Problems solved

- **Single-cycle:** `bne` took the wrong path — fixed the PC source logic to `PCSrc = Branch·Zero·¬isBNE + Branch·¬Zero·isBNE`; `slt` gave wrong results because registers were uninitialized; the branch address used a wrong sign extension.
- **Pipeline:** read/write conflict in the register file (solved with falling-edge writes); branch targets were miscomputed because of how the extended immediate was shifted (fixed to `pc_4 + (ext_imm(29 downto 0) & "00")`).

## Running it

Tools: **AMD Vivado 2024.2**, Digilent **Nexys A7** board.

1. Create a Vivado project, add the `.vhd` files of [`single-cycle/src`](single-cycle/src) or [`pipeline/src`](pipeline/src) (top entity: `test_env`) and the constraints file [`constraints/NexysA7_test_env.xdc`](constraints/NexysA7_test_env.xdc).
2. For the pipeline, run the behavioral simulation with [`pipeline/sim/test_env_tb.vhd`](pipeline/sim/test_env_tb.vhd).
3. Generate the bitstream, program the board, then step through the program with the button and inspect values with the switches `SW[7:5]`.

## Repository structure

```
├── single-cycle/src/    # IFetch, ID, EX, MEM, UC, MPG, SSD, test_env (top)
├── pipeline/src/        # the same units plus the four pipeline registers in test_env
├── pipeline/sim/        # testbench
├── constraints/         # Nexys A7 pin constraints
├── docs/                # documentation (PDF), RTL schematics, pipeline diagram (XLSX)
└── media/               # figures used in this README
```

## Author

**Marius Furdui** — Computer Science student, Technical University of Cluj-Napoca
