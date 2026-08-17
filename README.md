# MeshLink2AXI UVM Verification Environment

![SystemVerilog](https://img.shields.io/badge/SystemVerilog-IEEE1800-blue)
![UVM](https://img.shields.io/badge/UVM-1.2-orange)
![License](https://img.shields.io/badge/License-MIT-green)
![Status](https://img.shields.io/badge/Status-Portfolio%20Project-lightgrey)

A from-scratch UVM testbench for **MeshLink2AXI**, a fictional bridge that translates an original beat-based on-chip packet protocol ("MeshLink") into AXI4.

> **Note on originality:** This is an original, independently-built verification environment created as a portfolio project. It demonstrates the same architectural patterns and methodology (pre-registered reference-model checking for atomics, custom protocol driver/monitor implementation, exhaustive addressing-alignment coverage) used in professional ASIC/FPGA verification work, built from scratch with an original protocol and DUT design. No proprietary source code, protocol specification, signal naming, or opcode encoding from any employer or client is reproduced here.

## Overview

**MeshLink** is a small, original packet-framing protocol invented for this project: transactions are carried as a sequence of 64-bit "beats," each tagged with a 2-bit frame-state signal (`IDLE` / `HEAD` / `BODY` / `TAIL`). **MeshLink2AXI** is the (not-included) bridge DUT that would translate MeshLink traffic into AXI4 read/write transactions against a memory-mapped target.

No off-the-shelf verification IP exists for a made-up protocol like MeshLink, so this environment hand-builds the driver and monitor directly against the interface's beats - mirroring how a verification engineer would approach a genuinely custom, in-house interconnect protocol with no commercial VIP available.

The environment exists to demonstrate:

- A clean, idiomatic UVM class-based testbench structure (interface -> sequence item -> driver/monitor -> agent -> scoreboard -> env -> tests).
- A **reference-model scoreboard** with a *pre-registration* checking flow: the driver tells the scoreboard what to expect **before** driving a transaction's beats onto the bus, which is the only correct way to check read-modify-write atomics (the "before" value must be captured before the operation happens, not inferred afterward).
- Systematic coverage of addressing alignment, burst length, and read-modify-write arithmetic - the kinds of exhaustive corner cases that separate a real verification effort from a smoke test.

## Protocol

Every MeshLink transaction (in either direction) is a sequence of 64-bit beats:

| Beat  | Frame value | Contents                                                             |
|-------|-------------|-----------------------------------------------------------------------|
| HEAD  | `2'b01`     | opcode, tag, addressing size, posted flag, burst length, low address |
| EXT   | `2'b10`*    | optional - upper address bits, present only when the address exceeds 36 bits |
| BODY  | `2'b10`     | intermediate data beat (write/atomic operand, or read/atomic result) |
| TAIL  | `2'b11`     | final beat of the packet (last data beat, or the HEAD/EXT beat itself if there is no data) |

\* The EXT beat is framed identically to a BODY beat on the wire; it is distinguished by position (it always immediately follows HEAD when present) and, on the response side, by an explicit flag in the HEAD beat.

Opcodes are original to this project:

| Opcode | Meaning                          |
|--------|-----------------------------------|
| `READ` | plain memory read                 |
| `WRITE`| plain memory write                 |
| `ADD` / `XOR` / `OR` / `AND` | bitwise/arithmetic read-modify-write |
| `MIN` / `MAX` | signed-compare read-modify-write |
| `SWAP` | unconditional read-modify-write   |

Every atomic opcode returns the **pre-operation** value read from memory, then applies the operation - a common read-modify-write semantic used to build lock-free primitives on top of a simple bus.

Addressing granularity is swept across four sizes: **byte, halfword, word, doubleword** - each with every legal sub-doubleword byte offset.

### Example: a single-beat write transaction

```mermaid
sequenceDiagram
    participant DRV as meshlink_driver
    participant DUT as MeshLink2AXI
    participant MON as meshlink_monitor

    DRV->>DUT: HEAD (opcode=WRITE, addr, size, tag)
    DRV->>DUT: TAIL (write data beat)
    Note over DUT: DUT translates to an AXI4 write burst
    DUT-->>MON: HEAD (status, tag) - response, posted=0
    MON-->>MON: reassemble complete response item
```

## Architecture

```mermaid
flowchart TB
    subgraph ENV["meshlink_env"]
        direction TB
        subgraph AGENT["meshlink_agent"]
            SEQR["sequencer"] --> DRV["meshlink_driver"]
            MON["meshlink_monitor"]
        end
        SB["meshlink_scoreboard\n(shadow memory + expected-result queue)"]
    end

    SEQ["sequences\n(write/readback, burst sweep,\naddr granularity, atomics)"] --> SEQR

    DRV -- "1: expect_read(item)\n(before driving READ/atomic beats)" --> SB
    DRV -- "req channel beats" --> DUT["MeshLink2AXI DUT\n(placeholder in this repo)"]
    DRV -- "2: update_memory(item)\n(after driving WRITE/atomic beats)" --> SB

    DUT -- "rsp channel beats" --> MON
    MON -- "3: write(item)\nanalysis port - checks + pass/fail" --> SB

    style SB fill:#2b2b2b,stroke:#888,color:#fff
```

The pre-registration flow (steps 1-3 above) is the architectural centerpiece: by the time the monitor's `write()` callback fires with the DUT's actual response, the scoreboard already knows exactly what should come back - including, for atomics, the memory value that existed *before* the operation was applied.

## Verification Environment

| Component | File | Responsibility |
|-----------|------|-----------------|
| `meshlink_if` | `src/env/meshlink_if.sv` | Clock/reset, requester + responder beat channels, framing enum, lightweight protocol assertions |
| `meshlink_seq_item` | `src/env/meshlink_seq_item.sv` | Transaction fields: opcode, address, size, posted flag, burst length, data payload, response status |
| `meshlink_sequences` | `src/env/meshlink_sequences.sv` | Write/read-back, burst-length sweep, addressing-granularity sweep, atomic-opcode sequences |
| `meshlink_driver` | `src/agents/meshlink_driver.sv` | Drives beats per the HEAD/EXT/BODY/TAIL framing; pre-registers expectations and updates shadow memory |
| `meshlink_monitor` | `src/agents/meshlink_monitor.sv` | Reassembles DUT response beats into complete transactions, publishes via analysis port |
| `meshlink_agent` | `src/agents/meshlink_agent.sv` | Standard sequencer/driver/monitor wiring |
| `meshlink_scoreboard` | `src/env/meshlink_scoreboard.sv` | Shadow memory model, `expect_read()`, `update_memory()`, response checking and pass/fail tracking |
| `meshlink_env` | `src/env/meshlink_env.sv` | Instantiates agent + scoreboard, wires the scoreboard handle to the driver via `uvm_config_db` |
| `base_test` + 4 focused tests | `src/tests/` | Watchdog + topology setup, plus one test per coverage goal below |
| `tb_top` | `src/top/tb_top.sv` | Clock/reset generation, DUT + AXI4 stub instantiation, `run_test()`, waveform dump stub |

## What's Verified

**Tests** (`src/tests/`):

- `write_readback_test` - non-posted write followed by a read-back at the same address, across many addresses
- `burst_read_sweep_test` - burst-read length swept **1 through 8 beats**, at both a doubleword-aligned and a deliberately unaligned base address, across multiple base addresses
- `addr_granularity_test` - every addressing granularity (**byte, halfword, word, doubleword**) at every legal sub-doubleword byte offset
- `atomic_ops_test` - every invented atomic opcode against known-seeded memory content

**Atomic opcodes covered:** `ADD`, `XOR`, `OR`, `AND`, `MIN`, `MAX`, `SWAP` - each checked against a scoreboard-computed expected result, using the pre-operation value captured ahead of the bus activity.

**Burst-length coverage:** 1 to 8 data beats per transaction, inclusive.

**Addressing-alignment coverage:** byte / halfword / word / doubleword granularities, all legal sub-doubleword offsets, plus aligned and unaligned burst-read base addresses.

**Posted vs. non-posted:** the sequence item and scoreboard both distinguish posted writes (no response checked) from non-posted writes and reads/atomics (response checked).

## Repository Structure

```
meshlink-axi4-bridge-uvm-verification/
├── README.md
├── LICENSE
├── .gitignore
├── sim/
│   └── Makefile                       # Cadence Xcelium regression flow
└── src/
    ├── meshlink_pkg.sv                # UVM package tying everything together
    ├── env/
    │   ├── meshlink_if.sv             # MeshLink interface + framing enum
    │   ├── meshlink_seq_item.sv       # Transaction class
    │   ├── meshlink_sequences.sv      # Sequence library
    │   ├── meshlink_scoreboard.sv     # Reference-model scoreboard (centerpiece)
    │   └── meshlink_env.sv            # Environment wiring
    ├── agents/
    │   ├── meshlink_driver.sv         # Beat-level driver + pre-registration
    │   ├── meshlink_monitor.sv        # Response reassembly + analysis port
    │   └── meshlink_agent.sv          # Sequencer/driver/monitor wiring
    ├── tests/
    │   ├── base_test.sv               # Common base test (watchdog, topology)
    │   ├── write_readback_test.sv
    │   ├── burst_read_sweep_test.sv
    │   ├── addr_granularity_test.sv
    │   └── atomic_ops_test.sv
    └── top/
        ├── tb_top.sv                  # Testbench top: clock/reset, run_test()
        ├── axi4_if.sv                 # Generic AXI4 interface stub
        └── meshlink2axi_dut_stub.sv   # DUT placeholder (real RTL not included)
```

## Running the Regression

This repository is a testbench-architecture portfolio piece - the `MeshLink2AXI` DUT itself is a non-functional placeholder (see `src/top/meshlink2axi_dut_stub.sv`), so there is nothing meaningful to actually simulate against yet. The `sim/Makefile` is written the way a real Cadence Xcelium regression flow would be structured:

```bash
cd sim

# Elaborate only
make compile

# Run one focused test
make test TEST=atomic_ops_test

# Run one test with waveform dumping enabled
make waves TEST=burst_read_sweep_test

# Run the full focused-test regression list
make regress

# Clean simulation artifacts
make clean
```

Swap `meshlink2axi_dut_stub.sv` for real MeshLink2AXI RTL (matching the `meshlink_if` and `axi4_if` port lists) to actually exercise this environment end to end.

## Author

**Ajay Krishna Varma**
Hardware Verification Engineer (ASIC/FPGA, UVM)

- Email: [ajaymandapati4@gmail.com](mailto:ajaymandapati4@gmail.com)
- LinkedIn: [linkedin.com/in/ajay-varma-m-8071a4263](https://www.linkedin.com/in/ajay-varma-m-8071a4263/)

Licensed under the [MIT License](LICENSE).
