//------------------------------------------------------------------------------
// meshlink_if.sv
//
// MeshLink interface: clock/reset plus two independent beat-based channels.
//   - Requester channel (req_*)  : driven by the UVM driver toward the DUT.
//   - Responder channel (rsp_*)  : driven by the DUT, sampled by the monitor.
//
// MeshLink is an original, from-scratch packet-framing protocol invented for
// this project. Every transaction (request or response) is carried as a
// sequence of "beats" tagged with a 2-bit frame-state signal:
//
//   IDLE -> no valid beat this cycle
//   HEAD -> first beat of a transaction (packed header, see meshlink_seq_item)
//   BODY -> an intermediate data beat (0 or more)
//   TAIL -> final beat of the transaction (last data beat, or the only beat
//           for a pure control transaction)
//
// Backpressure is a simple ready/valid handshake per channel: a beat is
// transferred on any clock edge where valid && ready are both asserted.
//------------------------------------------------------------------------------

`ifndef MESHLINK_IF_SV
`define MESHLINK_IF_SV

// Frame-state encoding shared by both channels of the interface.
typedef enum logic [1:0] {
  ML_FRAME_IDLE = 2'b00,
  ML_FRAME_HEAD = 2'b01,
  ML_FRAME_BODY = 2'b10,
  ML_FRAME_TAIL = 2'b11
} meshlink_frame_e;

interface meshlink_if #(
  parameter int DATA_WIDTH = 64
) (
  input logic clk,
  input logic resetn
);

  // ---------------------------------------------------------------------
  // Requester channel: MeshLink initiator (driver) -> MeshLink2AXI (DUT)
  // ---------------------------------------------------------------------
  logic                     req_valid;
  logic                     req_ready;
  meshlink_frame_e          req_frame;
  logic [DATA_WIDTH-1:0]    req_data;

  // ---------------------------------------------------------------------
  // Responder channel: MeshLink2AXI (DUT) -> MeshLink initiator (monitor)
  // ---------------------------------------------------------------------
  logic                     rsp_valid;
  logic                     rsp_ready;
  meshlink_frame_e          rsp_frame;
  logic [DATA_WIDTH-1:0]    rsp_data;

  // Convenience beat-accepted expressions, used by both driver and monitor.
  function automatic bit req_beat_accepted();
    return (req_valid === 1'b1) && (req_ready === 1'b1);
  endfunction

  function automatic bit rsp_beat_accepted();
    return (rsp_valid === 1'b1) && (rsp_ready === 1'b1);
  endfunction

  // ---------------------------------------------------------------------
  // Driver-side modport: sequencer/driver own the requester channel and
  // sample the responder channel's ready (backpressure comes from the DUT).
  // ---------------------------------------------------------------------
  modport driver_mp (
    input  clk, resetn,
    output req_valid, req_frame, req_data,
    input  req_ready,
    input  rsp_valid, rsp_frame, rsp_data,
    output rsp_ready
  );

  // ---------------------------------------------------------------------
  // Monitor-side modport: purely passive observation of both channels.
  // ---------------------------------------------------------------------
  modport monitor_mp (
    input clk, resetn,
    input req_valid, req_ready, req_frame, req_data,
    input rsp_valid, rsp_ready, rsp_frame, rsp_data
  );

  // ---------------------------------------------------------------------
  // DUT-side modport: mirror image of driver_mp, used only in tb_top.
  // ---------------------------------------------------------------------
  modport dut_mp (
    input  clk, resetn,
    input  req_valid, req_frame, req_data,
    output req_ready,
    output rsp_valid, rsp_frame, rsp_data,
    input  rsp_ready
  );

  // ---------------------------------------------------------------------
  // Lightweight protocol assertions - framing must be legal even before
  // any checker class runs. Kept simple and DUT-agnostic on purpose.
  // ---------------------------------------------------------------------
  // A TAIL or BODY beat must not appear without a preceding HEAD in the
  // same transaction. This is tracked with a tiny state machine per channel.
`ifndef MESHLINK_IF_NO_ASSERTIONS
  logic req_in_pkt, rsp_in_pkt;

  always_ff @(posedge clk or negedge resetn) begin
    if (!resetn) begin
      req_in_pkt <= 1'b0;
    end else if (req_beat_accepted()) begin
      case (req_frame)
        ML_FRAME_HEAD: req_in_pkt <= 1'b1;
        ML_FRAME_TAIL: req_in_pkt <= 1'b0;
        default: ; // BODY/IDLE do not change state
      endcase
    end
  end

  always_ff @(posedge clk or negedge resetn) begin
    if (!resetn) begin
      rsp_in_pkt <= 1'b0;
    end else if (rsp_beat_accepted()) begin
      case (rsp_frame)
        ML_FRAME_HEAD: rsp_in_pkt <= 1'b1;
        ML_FRAME_TAIL: rsp_in_pkt <= 1'b0;
        default: ;
      endcase
    end
  end

  property p_no_body_without_head(in_pkt, valid_sig, frame_sig);
    @(posedge clk) disable iff (!resetn)
    (valid_sig && (frame_sig == ML_FRAME_BODY || frame_sig == ML_FRAME_TAIL)) |-> in_pkt;
  endproperty

  a_req_no_orphan_body: assert property (p_no_body_without_head(req_in_pkt, req_valid, req_frame))
    else $error("[meshlink_if] requester BODY/TAIL beat observed without an active HEAD");

  a_rsp_no_orphan_body: assert property (p_no_body_without_head(rsp_in_pkt, rsp_valid, rsp_frame))
    else $error("[meshlink_if] responder BODY/TAIL beat observed without an active HEAD");
`endif

endinterface : meshlink_if

`endif // MESHLINK_IF_SV
