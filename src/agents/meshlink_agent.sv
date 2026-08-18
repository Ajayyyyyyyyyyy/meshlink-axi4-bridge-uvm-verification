//------------------------------------------------------------------------------
// meshlink_agent.sv
//
// Standard UVM active agent wiring: sequencer <-> driver. A single agent
// owns both channels of meshlink_if (request out, response in) since
// MeshLink is point-to-point between one initiator and the MeshLink2AXI
// bridge under test - there is no need for separate initiator / target
// agents.
//
// The response-side monitor (which reconstructs response packets off
// meshlink_if for the scoreboard) is omitted from this excerpt - see the
// README.
//------------------------------------------------------------------------------

`ifndef MESHLINK_AGENT_SV
`define MESHLINK_AGENT_SV

typedef uvm_sequencer #(meshlink_seq_item) meshlink_sequencer;

class meshlink_agent extends uvm_agent;

  `uvm_component_utils(meshlink_agent)

  meshlink_sequencer sequencer;
  meshlink_driver     driver;

  function new(string name = "meshlink_agent", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);

    if (get_is_active() == UVM_ACTIVE) begin
      sequencer = meshlink_sequencer::type_id::create("sequencer", this);
      driver    = meshlink_driver::type_id::create("driver", this);
    end
  endfunction

  function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);
    if (get_is_active() == UVM_ACTIVE) begin
      driver.seq_item_port.connect(sequencer.seq_item_export);
    end
  endfunction

endclass : meshlink_agent

`endif // MESHLINK_AGENT_SV
