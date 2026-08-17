//------------------------------------------------------------------------------
// burst_read_sweep_test.sv
//
// Sweeps burst-read length from 1 to 8 beats at both aligned and unaligned
// base addresses, across a handful of randomized base addresses to widen
// address coverage run to run.
//------------------------------------------------------------------------------

`ifndef BURST_READ_SWEEP_TEST_SV
`define BURST_READ_SWEEP_TEST_SV

class burst_read_sweep_test extends base_test;

  `uvm_component_utils(burst_read_sweep_test)

  function new(string name = "burst_read_sweep_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  task run_phase(uvm_phase phase);
    meshlink_burst_read_sweep_seq seq;
    super.run_phase(phase);

    for (int unsigned pass = 0; pass < 4; pass++) begin
      seq = meshlink_burst_read_sweep_seq::type_id::create($sformatf("seq_%0d", pass));
      if (!seq.randomize() with { base_addr inside {[64'h2000 : 64'h4000]}; })
        `uvm_fatal(get_type_name(), "sequence randomization failed")
      seq.start(env.agent.sequencer);
    end

    finish_test(phase);
  endtask

endclass : burst_read_sweep_test

`endif // BURST_READ_SWEEP_TEST_SV
