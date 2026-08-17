//------------------------------------------------------------------------------
// meshlink2axi_dut_stub.sv
//
// PLACEHOLDER MODULE ONLY.
//
// The actual MeshLink2AXI RTL is not part of this repository. This project
// is a portfolio verification environment: it demonstrates the testbench
// architecture (interface, driver, monitor, scoreboard, sequences, tests)
// built to verify such a bridge, not a working synthesizable bridge
// implementation. This stub exists only so tb_top.sv has something to bind
// the meshlink_if and axi4_if ports to and is intentionally non-functional
// - it always deasserts ready on both channels and drives no response
// traffic. Swap this module out for real MeshLink2AXI RTL to actually run
// the environment against a DUT.
//------------------------------------------------------------------------------

`ifndef MESHLINK2AXI_DUT_STUB_SV
`define MESHLINK2AXI_DUT_STUB_SV

module meshlink2axi_dut_stub (
  meshlink_if.dut_mp  mesh,
  axi4_if.master_mp   axi
);

  // Requester channel: never accept a beat (stub has no real datapath).
  assign mesh.req_ready = 1'b0;

  // Responder channel: never issue a response.
  assign mesh.rsp_valid = 1'b0;
  assign mesh.rsp_frame = ML_FRAME_IDLE;
  assign mesh.rsp_data  = '0;

  // AXI4 master side: idle, no outbound requests.
  assign axi.awvalid = 1'b0;
  assign axi.awid    = '0;
  assign axi.awaddr  = '0;
  assign axi.awlen   = '0;
  assign axi.awsize  = '0;
  assign axi.awburst = '0;

  assign axi.wvalid = 1'b0;
  assign axi.wdata  = '0;
  assign axi.wstrb  = '0;
  assign axi.wlast  = 1'b0;

  assign axi.bready = 1'b1;

  assign axi.arvalid = 1'b0;
  assign axi.arid    = '0;
  assign axi.araddr  = '0;
  assign axi.arlen   = '0;
  assign axi.arsize  = '0;
  assign axi.arburst = '0;

  assign axi.rready = 1'b1;

endmodule : meshlink2axi_dut_stub

`endif // MESHLINK2AXI_DUT_STUB_SV
