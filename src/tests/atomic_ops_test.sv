//------------------------------------------------------------------------------
// atomic_ops_test.sv
//
// Exercises every invented atomic read-modify-write opcode (ADD, XOR, OR,
// AND, MIN, MAX, SWAP) at several target addresses. Relies on the
// scoreboard's expect_read()/update_memory() pre-registration flow to
// verify that the DUT returns the correct pre-operation value for each op.
//------------------------------------------------------------------------------

`ifndef ATOMIC_OPS_TEST_SV
`define ATOMIC_OPS_TEST_SV

class atomic_ops_test extends base_test;

  `uvm_component_utils(atomic_ops_test)

  function new(string name = "atomic_ops_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  task run_phase(uvm_phase phase);
    meshlink_atomic_ops_seq seq;
    super.run_phase(phase);

    for (int unsigned i = 0; i < 8; i++) begin
      seq = meshlink_atomic_ops_seq::type_id::create($sformatf("seq_%0d", i));
      if (!seq.randomize() with { addr == (64'h7000 + (i * 64'h100)); })
        `uvm_fatal(get_type_name(), "sequence randomization failed")
      seq.start(env.agent.sequencer);
    end

    finish_test(phase);
  endtask

endclass : atomic_ops_test

`endif // ATOMIC_OPS_TEST_SV
