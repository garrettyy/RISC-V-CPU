

# RISC-V 32-Bit CPU and FPGA System

## Overview
This project features a custom 32-bit RISC-V processor built from scratch in SystemVerilog.

Currently, the CPU successfully runs a real-time bare-metal software application (a crawling Snake animation) on a Basys 3 FPGA. A video demonstration of this working on the physical hardware is included in the repository.

<img width="310" height="165" alt="Screenshot 2027-01-01 at 12 23 12 AM" src="https://github.com/user-attachments/assets/062551ec-f7d8-4063-a2a9-f8301784d575" />
<img width="677" height="313" alt="Screenshot 2027-01-01 at 12 22 11 AM" src="https://github.com/user-attachments/assets/61867d4b-814f-4791-baa9-c28ecabf0fa6" />

## Architecture & Implementation
* **Reference Schematic vs. Custom Design**: The baseline architecture follows a classic 5-stage pipelined RISC-V datapath (Fetch, Decode, Execute, Memory, Writeback) with a dedicated branch comparator in EX, `PC + 4` computed in MEM for `JAL`/`JALR` return addresses, and a `lui` path bypassing the ALU to load immediates directly.
* **5-Stage Pipelined Datapath (`RISCV.sv`)**: Implements `IF/ID`, `ID/EX`, `EX/MEM`, and `MEM/WB` pipeline registers connecting a control unit, 32x32 register file with `WB → ID` bypassing, immediate generator, optimized ALU, dedicated branch comparator (`branch_comp.sv`), hazard unit (`hazard_unit.sv`), and instruction/data memories.
* **Data Forwarding & Load-Use Stalling (`hazard_unit.sv`)**: Resolves RAW hazards via `EX/MEM → EX` (priority 1) and `MEM/WB → EX` (priority 2) forwarding placed *before* the `AluSrc` muxes, feeding the ALU, `branch_comp`, and store/MMIO data (`write_data_st_MEM`). Detects load-use hazards between EX and ID (`MemtoReg_EX`) to hold `PC_IF` and `IF/ID` while inserting a 1-cycle bubble in `ID/EX`, and guards both forwarding and stalling with `RegWrite` and `write_addr != 0`.
* **Static Predict-Not-Taken Branch Prediction & Flushing**: Fetches `PC_IF + 4` speculatively each cycle and resolves branches/jumps in EX (`JB_taken = ResSrc_EX && (Jump_EX || equal_EX)`). On a taken branch or jump, `PC_IF` redirects to `result_EX[7:0]` (with priority over `stall`) and `IF/ID` (`instr_ID`) plus `ID/EX` side-effect controls (`RegWrite_EX`, `MemWrite_EX`, `ResSrc_EX`, `MemtoReg_EX`) are flushed to NOPs (2-cycle penalty).
* **Optimized ALU**: The ALU features hardware resource sharing to minimize FPGA slice utilization (e.g., reusing the adder for subtraction and comparison operations).
* **Advanced Instruction Support**: The datapath natively supports `AUIPC` (Position Independent Code), `JAL`, and `JALR` (Register Jumps) by computing `PC + imm` (`BEQ`, `JAL`, `AUIPC`) and `rs1 + imm` (`JALR`) directly in the ALU via `AluSrc1`/`AluSrc2`.
* **MMIO Wrapper (`top.sv`)**: The top-level wrapper instantiates the RISC-V core and routes a specific memory address space (`0x00007FF0`) to memory-mapped I/O (MMIO). This allows the CPU's assembly instructions to directly control a multiplexed 4-digit 7-segment display on the Basys 3 FPGA via hardware-driven clock division and refresh counters.

### Control Unit Flags (`control_unit.sv`)
Different RISC-V implementations use slightly different control signals. Here is what each flag in this design does:

| Flag | Purpose | Asserted For |
|------|---------|--------------|
| `RegWrite` | Enables writing `write_data_reg_WB` into `rd` in the Register File during WB. | `R-type`, `I-type`, `LW`, `JAL`, `LUI`, `JALR`, `AUIPC` |
| `AluSrc1` | Selects ALU input `A`: `1` = `PC_EX` (PC-relative math), `0` = `rs1` (`addr1_data_EX`). | `BEQ`, `JAL`, `AUIPC` |
| `AluSrc2` | Selects ALU input `B`: `1` = `imm_EX`, `0` = `rs2` (`addr2_data_EX`). | `I-type`, `LW`, `SW`, `BEQ`, `JAL`, `JALR`, `AUIPC` |
| `MemWrite` | Enables writing `rs2` to Data Memory or MMIO during MEM (split by `isIO` into `IsMemWrite` / `IOWriteEn`). | `SW` |
| `MemtoReg` | Selects loaded memory/MMIO data (`read_data_WB`) instead of `result_WB` in the WB mux. | `LW` |
| `lui` | Selects the immediate (`imm_WB`) directly in the WB mux, bypassing the ALU result. | `LUI` |
| `Jump` | Marks unconditional jumps: forces PC redirect to `result_EX[7:0]` in EX and selects `PC + 4` as the WB return address. | `JAL`, `JALR` |
| `ResSrc` | Flags that `result_EX` holds a candidate next-PC target instead of defaulting to `PC_IF + 4`. | `BEQ`, `JAL`, `JALR` |
| `AluOp` `[3:0]` | Selects the ALU operation (`ADD` for address/target ops, `{funct7[5], funct3}` for `R-type`, `{1'b0, funct3}` for `I-type`). | All instructions |

* **Why there is no `MemRead`:** `data_memory` performs combinational reads with no side effects, and the WB mux only selects `read_data_WB` when `MemtoReg_WB` is `1`. Since `LW` is the only load, `MemtoReg` is identical to `MemRead` (and can also double for load-use hazard detection in EX). A separate `MemRead` would only be needed for synchronous BRAM read-enables or MMIO peripherals with read side-effects (e.g., popping a buffer on read).
* **Why there is no `Branch` (using `Jump` + `ResSrc` only):** Because `ResSrc` identifies all control-transfer instructions (`BEQ`, `JAL`, `JALR`), `Jump` alone distinguishes unconditional jumps from conditional branches:
  * `ResSrc = 0` → sequential fetch (`PC_IF + 4`)
  * `ResSrc = 1, Jump = 1` → unconditional jump (`JAL`/`JALR`), always redirect `PC_IF` to `result_EX[7:0]`
  * `ResSrc = 1, Jump = 0` → conditional branch (`BEQ`), redirect `PC_IF` to `result_EX[7:0]` only when `branch_comp` asserts `equal_EX` (otherwise `PC_IF + 4`)

## Key Design Decisions

- **ALU Hardware Resource Sharing (Area vs. Speed Tradeoff):** Instead of instantiating separate adder, subtractor, and comparator hardware blocks, the ALU heavily reuses a single core adder. Subtraction is executed via two's complement, and Set-Less-Than operations evaluate the flags of this shared adder's output rather than doing independent comparisons. This explicit hardware reuse reduced CARRY4 primitive utilization on the FPGA by 62%, saving logic area at the expense of a slightly deeper combinational path.
- **Verification-Driven Bug Resolution (SLT Overflow):** During verification with a self-checking testbench, a critical edge-case bug was discovered in the ALU's `SLT` (Set Less Than) logic. A naive subtraction-based comparison (relying solely on the sign bit of `A - B`) failed during arithmetic overflow—for example, subtracting a large negative number from a large positive number incorrectly evaluated as a negative result. To resolve this without adding a dedicated comparator, I engineered a hardware fix that explicitly calculates subtraction overflow (`assign overflow = (A[31] ^ B[31]) & (A[31] ^ adder_result[31]);`) and XORs this flag with the sum's sign bit to correct the logic inversion. This ensures 100% accurate signed comparisons across all mathematical boundaries.
- **Datapath Routing for Advanced Instructions:** The Program Counter (`PC_EX`) is routed directly into the primary ALU input multiplexer (`AluSrc1`), while a dedicated `branch_comp` module evaluates `rs1` vs. `rs2` in parallel. This lets the ALU compute `AUIPC`, `BEQ`, and `JAL` targets (`PC + imm`) as well as `JALR` (`rs1 + imm`) without a separate branch/jump target adder—and allowed removing the redundant `Branch` flag in favor of `ResSrc` + `Jump`.
- **Pipeline Hazard & Forwarding Design:** Forwarding runs *before* `AluSrc1`/`AluSrc2` so it covers ALU operands, `branch_comp`, `JALR`, and `SW`/MMIO store data simultaneously without overwriting `PC_EX` or `imm_EX`. Because `JAL` and `JALR` always flush two younger instructions, a jump can never be in MEM while its consumer is in EX—so `PC + 4` never needs an `EX/MEM` forwarding path (`reg_file.sv`'s `WB → ID` bypass handles the return address cleanly). Load-use stalls compare EX vs. ID to stop consumers before they enter EX, avoiding `ID/EX` holds or `JB_taken` gating.
- **Evolving Tradeoff (`LUI` Forwarding Path):** Deferring `LUI` immediate selection to WB originally shortened the EX path when there was no forwarding. Once forwarding was added, muxing `lui_MEM ? imm_MEM : result_MEM` moved that same 2:1 mux onto the input side of EX; a future cleanup could fold `lui_EX ? imm_EX : result_EX` right before `EX/MEM` to eliminate `imm_MEM`, `imm_WB`, `lui_MEM`, and `lui_WB` (saving 66 flip-flops) at the same EX mux depth.
- **Hardware/Software Partitioning (MMIO):** The top-level wrapper handles memory-mapped I/O (MMIO) by trapping writes to address `0x00007FF0`. Crucially, rather than implementing a hardware hex-to-7-segment decoder, the design exposes raw LED segment control to the software. The Snake assembly program manually calculates the specific active-low bit patterns required for animation and writes them directly to the display register. This tradeoff shifts complexity into the software, drastically simplifying the hardware peripheral footprint.
- **Decoupled Clock Domains for Display:** The CPU and memories run on a 10 MHz clock derived from a clock divider, providing the software loop delays enough time to create visible animation speeds. However, the multiplexed 4-digit 7-segment display uses an independent refresh counter to cycle the anodes at ~380 Hz. This ensures the physical display remains flicker-free regardless of the CPU's execution speed.

## Memory Initialization (ROM & RAM)
The CPU's instruction memory and data memory are initialized using SystemVerilog's `$readmemh` system task. I have included two specific text files in this repository so the project can be simulated and synthesized out-of-the-box:
* **`insmem_rv32.txt`**: Contains the compiled RISC-V machine code (hexadecimal instructions) loaded directly into `ROM.sv` to run the software application.
* **`datamem_h.txt`**: Pre-loads the Data Memory (`data_mem.sv`) with required animation frames (7-segment display hexadecimal patterns) and the software delay limits.

*(Note for Vivado: When generating a bitstream, ensure these `.txt` files are added to the project as Design Sources so the synthesizer correctly flashes the initial states into the FPGA's block RAM).*

## Future Roadmap


### 1. Additional B-Type and S-Type Instructions
Focusing on completing the most commonly used branch and store instructions via `funct3` decoding:
* **B-Type Branch Instructions**: Expand branching beyond `BEQ` to support `BNE`, `BLT`, `BGE`, `BLTU`, and `BGEU` using a branch comparator in the Execute stage.
* **S-Type Store Instructions**: Expand stores beyond `SW` to support `SB` and `SH` using `funct3` and byte-offset (`addr[1:0]`) byte-enable masking in Data Memory.

### 2. Verification Scope
Advanced verification methodologies (such as an automated self-checking inline-assembler testbench) are not planned for this project. Verification is kept to basic simulation and FPGA hardware testing so the focus stays on RTL design and pipelined microarchitecture.
