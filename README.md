# MeshLink2AXI UVM Verification Environment

![SystemVerilog](https://img.shields.io/badge/SystemVerilog-IEEE1800-blue)
![UVM](https://img.shields.io/badge/UVM-1.2-orange)
![License](https://img.shields.io/badge/License-Portfolio%20Review%20Only-lightgrey)
![Status](https://img.shields.io/badge/Status-Portfolio%20Project-lightgrey)

A from-scratch UVM testbench excerpt for **MeshLink2AXI**, a fictional bridge that translates an original beat-based on-chip packet protocol ("MeshLink") into AXI4.

> **Note on originality:** This is an original, independently-built verification environment created as a portfolio project. It demonstrates the same architectural patterns and methodology (pre-registered reference-model checking for atomics, custom protocol driver/monitor implementation, exhaustive addressing-alignment coverage) used in professional ASIC/FPGA verification work, built from scratch with an original protocol and DUT design. No proprietary source code, protocol specification, signal naming, or opcode encoding from any employer or client is reproduced here.

## Overview

**MeshLink** is a small, original packet-framing protocol invented for this project: transactions are carried as a sequence of 64-bit "beats," each tagged with a 2-bit frame-state signal (`IDLE` / `HEAD` / `BODY` / `TAIL`). **MeshLink2AXI** is the (not-included) bridge DUT that would translate MeshLink traffic into AXI4 read/write transactions against a memory-mapped target.

No off-the-shelf verification IP exists for a made-up protocol like MeshLink, so this environment hand-builds the driver directly against the interface's beats - mirroring how a verification engineer would approach a genuinely custom, in-house interconnect protocol with no commercial VIP available.

**This repository is a curated excerpt**, not the complete environment. It keeps the
technical centerpiece — the interface, transaction class, driver (including the
pre-registration integration pattern), and the full reference-model scoreboard — plus
one representative sequence and test. The response-side monitor, three of the four
sequences/tests (burst-length sweep, addressing-granularity sweep, atomic-ops), and
the top-level/DUT-stub wiring are intentionally left out; what they covered is
described below instead. Critically, **the atomic-operation arithmetic itself is
still fully present** in `meshlink_scoreboard.sv` (unchanged) — that's the part
actually worth reading.

The environment exists to demonstrate:

- A clean, idiomatic UVM class-based testbench structure (interface -> sequence item -> driver -> agent -> scoreboard -> env -> tests).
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

Every atomic opcode returns the **pre-operation** value read from memory, then applies the operation - a common read-modify-write semantic used to build lock-free primitives on top of a simple bus. The full arithmetic for all seven opcodes is implemented in `meshlink_scoreboard.sv`, included in this repo in full.

Addressing granularity is swept across four sizes: **byte, halfword, word, doubleword** - each with every legal sub-doubleword byte offset (exercised by the omitted `addr_granularity_test`; the granularity enum and sizing logic are still visible in `meshlink_seq_item.sv`).

### Example: a single-beat write transaction

```mermaid
sequenceDiagram
    participant DRV as meshlink_driver
    participant DUT as MeshLink2AXI
    participant MON as meshlink_monitor (not included)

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
            MON["meshlink_monitor\n(not included)"]
        end
        SB["meshlink_scoreboard\n(shadow memory + expected-result queue)\nfull implementation included"]
    end

    SEQ["meshlink_write_readback_seq\n(shown) — 3 other sequences not included"] --> SEQR

    DRV -- "1: expect_read(item)\n(before driving READ/atomic beats)" --> SB
    DRV -- "req channel beats" --> DUT["MeshLink2AXI DUT\n(placeholder, not included)"]
    DRV -- "2: update_memory(item)\n(after driving WRITE/atomic beats)" --> SB

    DUT -. "rsp channel beats" .-> MON
    MON -. "3: write(item)\nanalysis port - checks + pass/fail" .-> SB

    style SB fill:#2b2b2b,stroke:#888,color:#fff
```

The pre-registration flow (steps 1-3 above) is the architectural centerpiece: by the time the monitor's `write()` callback fires with the DUT's actual response, the scoreboard already knows exactly what should come back - including, for atomics, the memory value that existed *before* the operation was applied. Steps 1 and 2 (the driver's half of this pattern) are fully included here; step 3 (the monitor) is described but not included.

## Verification Environment

| Component | File | Included? | Responsibility |
|-----------|------|-----------|-----------------|
| `meshlink_if` | `src/env/meshlink_if.sv` | ✅ | Clock/reset, requester + responder beat channels, framing enum, lightweight protocol assertions |
| `meshlink_seq_item` | `src/env/meshlink_seq_item.sv` | ✅ | Transaction fields: opcode, address, size, posted flag, burst length, data payload, response status |
| `meshlink_sequences` | `src/env/meshlink_sequences.sv` | Partial | Write/read-back sequence included; burst-length sweep, addressing-granularity sweep, and atomic-opcode sequences omitted |
| `meshlink_driver` | `src/agents/meshlink_driver.sv` | ✅ | Drives beats per the HEAD/EXT/BODY/TAIL framing; pre-registers expectations and updates shadow memory |
| `meshlink_monitor` | — | ❌ omitted | Reassembles DUT response beats into complete transactions, publishes via analysis port |
| `meshlink_agent` | `src/agents/meshlink_agent.sv` | ✅ | Sequencer/driver wiring (monitor instantiation removed to match the above) |
| `meshlink_scoreboard` | `src/env/meshlink_scoreboard.sv` | ✅ full | Shadow memory model, `expect_read()`, `update_memory()`, response checking and pass/fail tracking — including all 7 atomic-opcode arithmetic implementations |
| `meshlink_env` | `src/env/meshlink_env.sv` | ✅ | Instantiates agent + scoreboard, wires the scoreboard handle to the driver via `uvm_config_db` |
| `base_test` + `write_readback_test` | `src/tests/` | ✅ (1 of 4) | Watchdog + topology setup, plus one representative test |
| `tb_top`, `axi4_if`, DUT stub | — | ❌ omitted | Top-level wiring, AXI4-side interface, and the (always non-functional) DUT placeholder |

## What's Verified

**Included in this repo:**

- `write_readback_test` - non-posted write followed by a read-back at the same address, across many addresses

**Described here, not included:**

- `burst_read_sweep_test` - burst-read length swept **1 through 8 beats**, at both a doubleword-aligned and a deliberately unaligned base address, across multiple base addresses
- `addr_granularity_test` - every addressing granularity (**byte, halfword, word, doubleword**) at every legal sub-doubleword byte offset
- `atomic_ops_test` - every invented atomic opcode against known-seeded memory content (the checking logic these exercise is still visible in full in `meshlink_scoreboard.sv`)

**Atomic opcodes covered by the scoreboard's arithmetic (fully included):** `ADD`, `XOR`, `OR`, `AND`, `MIN`, `MAX`, `SWAP` - each checked against a scoreboard-computed expected result, using the pre-operation value captured ahead of the bus activity.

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
    │   ├── meshlink_sequences.sv      # write-readback sequence (1 of 4)
    │   ├── meshlink_scoreboard.sv     # Reference-model scoreboard (centerpiece, full)
    │   └── meshlink_env.sv            # Environment wiring
    ├── agents/
    │   ├── meshlink_driver.sv         # Beat-level driver + pre-registration
    │   └── meshlink_agent.sv          # Sequencer/driver wiring
    └── tests/
        ├── base_test.sv               # Common base test (watchdog, topology)
        └── write_readback_test.sv
```

## Running the Regression

This repository is a testbench-architecture portfolio piece - the `MeshLink2AXI` DUT, top-level testbench, and AXI4-side interface are intentionally not included, so there is nothing to actually simulate against. The `sim/Makefile` is written the way a real Cadence Xcelium regression flow would be structured:

```bash
cd sim

# Elaborate only
make compile

# Run the included test
make test TEST=write_readback_test

# Clean simulation artifacts
make clean
```

## Author

**Ajay Krishna Varma**
Hardware Verification Engineer (ASIC/FPGA, UVM)

- Email: [ajaymandapati4@gmail.com](mailto:ajaymandapati4@gmail.com)
- LinkedIn: [linkedin.com/in/ajay-varma-m-8071a4263](https://www.linkedin.com/in/ajay-varma-m-8071a4263/)

Published for portfolio review only — see [LICENSE](LICENSE). Not open source; no
reuse permission is granted.
