//------------------------------------------------------------------------------
// tb_top.sv
//
// Testbench top: clock/reset generation, MeshLink2AXI DUT (stub)
// instantiation, generic AXI4 interface stub on the memory-mapped side,
// UVM config_db wiring of the virtual interface, waveform dump stub, and
// the run_test() entry point.
//------------------------------------------------------------------------------

`timescale 1ns / 1ps

import uvm_pkg::*;
`include "uvm_macros.svh"
import meshlink_pkg::*;

module tb_top;

  localparam real CLK_PERIOD_NS = 10.0; // 100 MHz

  logic clk;
  logic resetn;

  // ---------------------------------------------------------------------
  // Clock generation
  // ---------------------------------------------------------------------
  initial clk = 1'b0;
  always #(CLK_PERIOD_NS / 2.0) clk = ~clk;

  // ---------------------------------------------------------------------
  // Reset generation: held low for the first few cycles, then released
  // synchronously to the falling edge to give the DUT a clean setup.
  // ---------------------------------------------------------------------
  initial begin
    resetn = 1'b0;
    repeat (5) @(negedge clk);
    resetn = 1'b1;
  end

  // ---------------------------------------------------------------------
  // Interfaces
  // ---------------------------------------------------------------------
  meshlink_if #(.DATA_WIDTH(64)) mesh_if (.clk(clk), .resetn(resetn));
  axi4_if     #(.ADDR_WIDTH(64), .DATA_WIDTH(64), .ID_WIDTH(4)) axi_if (.clk(clk), .resetn(resetn));

  // ---------------------------------------------------------------------
  // DUT (placeholder - see meshlink2axi_dut_stub.sv). Swap this module
  // instantiation out for real MeshLink2AXI RTL to run against real logic;
  // that RTL is proprietary and intentionally not included here.
  // ---------------------------------------------------------------------
  meshlink2axi_dut_stub u_dut (
    .mesh (mesh_if.dut_mp),
    .axi  (axi_if.master_mp)
  );

  // ---------------------------------------------------------------------
  // UVM wiring: publish the virtual interface for the agent's driver and
  // monitor to pick up via uvm_config_db in their build_phase.
  // ---------------------------------------------------------------------
  initial begin
    uvm_config_db#(virtual meshlink_if)::set(null, "uvm_test_top.env.agent.*", "vif", mesh_if);
  end

  // ---------------------------------------------------------------------
  // Waveform dump stub - enabled via +WAVES on the simulator command line
  // (wired up in sim/Makefile). Uses FSDB/SHM-agnostic $dumpfile/$dumpvars
  // here; swap for $fsdbDumpvars or equivalent if using a vendor-specific
  // waveform database.
  // ---------------------------------------------------------------------
  initial begin
    if ($test$plusargs("WAVES")) begin
      $dumpfile("waves.vcd");
      $dumpvars(0, tb_top);
    end
  end

  // ---------------------------------------------------------------------
  // UVM entry point
  // ---------------------------------------------------------------------
  initial begin
    run_test();
  end

endmodule : tb_top
