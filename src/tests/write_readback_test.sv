//------------------------------------------------------------------------------
// write_readback_test.sv
//
// Basic sanity test: issues a series of non-posted write-then-read-back
// transactions at different addresses and lets the scoreboard confirm the
// data comes back unchanged.
//------------------------------------------------------------------------------

`ifndef WRITE_READBACK_TEST_SV
`define WRITE_READBACK_TEST_SV

class write_readback_test extends base_test;

  `uvm_component_utils(write_readback_test)

  function new(string name = "write_readback_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  task run_phase(uvm_phase phase);
    meshlink_write_readback_seq seq;
    super.run_phase(phase); // arms the watchdog and raises the objection

    for (int unsigned i = 0; i < 16; i++) begin
      seq = meshlink_write_readback_seq::type_id::create($sformatf("seq_%0d", i));
      if (!seq.randomize() with { addr == (64'h1000 + (i * 64'h40)); })
        `uvm_fatal(get_type_name(), "sequence randomization failed")
      seq.start(env.agent.sequencer);
    end

    finish_test(phase);
  endtask

endclass : write_readback_test

`endif // WRITE_READBACK_TEST_SV
