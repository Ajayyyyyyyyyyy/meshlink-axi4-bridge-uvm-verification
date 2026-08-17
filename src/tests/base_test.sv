//------------------------------------------------------------------------------
// base_test.sv
//
// Common base class for all MeshLink2AXI tests: builds the environment,
// grabs the virtual interface from the top-level config db, and provides a
// shared watchdog timeout so a hung test fails cleanly instead of running
// forever.
//------------------------------------------------------------------------------

`ifndef MESHLINK_BASE_TEST_SV
`define MESHLINK_BASE_TEST_SV

class base_test extends uvm_test;

  `uvm_component_utils(base_test)

  meshlink_env env;

  // Watchdog, in ns; individual tests may override before run_phase ends.
  protected time timeout_ns = 100_000ns;

  function new(string name = "base_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    env = meshlink_env::type_id::create("env", this);
  endfunction

  function void end_of_elaboration_phase(uvm_phase phase);
    super.end_of_elaboration_phase(phase);
    uvm_top.print_topology();
  endfunction

  task run_phase(uvm_phase phase);
    phase.raise_objection(this, "base_test starting");
    fork
      begin
        #(timeout_ns);
        `uvm_fatal("BASE_TEST", $sformatf("watchdog timeout after %0t - test did not complete", timeout_ns))
      end
    join_none
  endtask

  // Subclasses call this once their sequence(s) have finished, to drop the
  // objection raised in run_phase above.
  protected function void finish_test(uvm_phase phase);
    phase.drop_objection(this, "base_test complete");
  endfunction

  function void report_phase(uvm_phase phase);
    uvm_report_server svr;
    super.report_phase(phase);
    svr = uvm_report_server::get_server();
    if (svr.get_severity_count(UVM_FATAL) + svr.get_severity_count(UVM_ERROR) > 0) begin
      `uvm_info("BASE_TEST", "TEST RESULT: FAIL", UVM_NONE)
    end else begin
      `uvm_info("BASE_TEST", "TEST RESULT: PASS", UVM_NONE)
    end
  endfunction

endclass : base_test

`endif // MESHLINK_BASE_TEST_SV
