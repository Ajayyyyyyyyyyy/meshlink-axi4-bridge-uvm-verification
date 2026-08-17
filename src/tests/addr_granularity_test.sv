//------------------------------------------------------------------------------
// addr_granularity_test.sv
//
// Sweeps every addressing granularity MeshLink supports (byte, halfword,
// word, doubleword) across every legal sub-doubleword byte offset, at
// several base addresses.
//------------------------------------------------------------------------------

`ifndef ADDR_GRANULARITY_TEST_SV
`define ADDR_GRANULARITY_TEST_SV

class addr_granularity_test extends base_test;

  `uvm_component_utils(addr_granularity_test)

  function new(string name = "addr_granularity_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  task run_phase(uvm_phase phase);
    meshlink_addr_granularity_seq seq;
    super.run_phase(phase);

    for (int unsigned pass = 0; pass < 6; pass++) begin
      seq = meshlink_addr_granularity_seq::type_id::create($sformatf("seq_%0d", pass));
      if (!seq.randomize() with { base_addr inside {[64'h5000 : 64'h6000]}; })
        `uvm_fatal(get_type_name(), "sequence randomization failed")
      seq.start(env.agent.sequencer);
    end

    finish_test(phase);
  endtask

endclass : addr_granularity_test

`endif // ADDR_GRANULARITY_TEST_SV
