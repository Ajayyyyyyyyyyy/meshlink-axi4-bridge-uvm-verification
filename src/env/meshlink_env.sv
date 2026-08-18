//------------------------------------------------------------------------------
// meshlink_env.sv
//
// Top-level verification environment: wires the MeshLink agent to the
// reference-model scoreboard. The scoreboard handle is pushed to the driver
// through uvm_config_db during build_phase, matching the real-world pattern
// of a driver that pre-registers expected results directly against the
// scoreboard before it drives any bus activity.
//
// In the full environment, the agent's response-side monitor also connects
// to scoreboard.rsp_export via an analysis port; that monitor is omitted
// from this excerpt (see the README), so that connection isn't wired here.
//------------------------------------------------------------------------------

`ifndef MESHLINK_ENV_SV
`define MESHLINK_ENV_SV

class meshlink_env extends uvm_env;

  `uvm_component_utils(meshlink_env)

  meshlink_agent      agent;
  meshlink_scoreboard scoreboard;

  function new(string name = "meshlink_env", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);

    agent      = meshlink_agent::type_id::create("agent", this);
    scoreboard = meshlink_scoreboard::type_id::create("scoreboard", this);

    // Hand the scoreboard handle to the driver so it can call
    // expect_read()/update_memory() directly, ahead of / after driving
    // bus beats respectively.
    uvm_config_db#(meshlink_scoreboard)::set(this, "agent.driver", "scoreboard", scoreboard);
  endfunction

endclass : meshlink_env

`endif // MESHLINK_ENV_SV
