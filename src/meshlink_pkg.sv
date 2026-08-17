//------------------------------------------------------------------------------
// meshlink_pkg.sv
//
// UVM package pulling together every class in the MeshLink2AXI verification
// environment, in dependency order. meshlink_if.sv is compiled as a
// separate, standalone file (interfaces cannot live inside a package) ahead
// of this package - see sim/Makefile for compile ordering.
//------------------------------------------------------------------------------

`ifndef MESHLINK_PKG_SV
`define MESHLINK_PKG_SV

package meshlink_pkg;

  import uvm_pkg::*;
  `include "uvm_macros.svh"

  // ---- Env: transaction, sequences, reference-model scoreboard --------
  `include "env/meshlink_seq_item.sv"
  `include "env/meshlink_sequences.sv"
  `include "env/meshlink_scoreboard.sv"

  // ---- Agents: driver, monitor, agent wrapper --------------------------
  `include "agents/meshlink_driver.sv"
  `include "agents/meshlink_monitor.sv"
  `include "agents/meshlink_agent.sv"

  // ---- Env top ----------------------------------------------------------
  `include "env/meshlink_env.sv"

  // ---- Tests --------------------------------------------------------------
  `include "tests/base_test.sv"
  `include "tests/write_readback_test.sv"
  `include "tests/burst_read_sweep_test.sv"
  `include "tests/addr_granularity_test.sv"
  `include "tests/atomic_ops_test.sv"

endpackage : meshlink_pkg

`endif // MESHLINK_PKG_SV
