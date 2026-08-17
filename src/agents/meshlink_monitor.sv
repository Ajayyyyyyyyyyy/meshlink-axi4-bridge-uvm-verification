//------------------------------------------------------------------------------
// meshlink_monitor.sv
//
// Passively observes the responder channel of meshlink_if (DUT-issued
// MeshLink traffic), reassembles HEAD/EXT/BODY/TAIL beats into a complete
// meshlink_seq_item, and publishes it via analysis port for scoreboard
// checking.
//
// The monitor also observes the requester channel purely for coverage /
// logging purposes (not shown in detail here beyond a simple beat trace),
// since the response reassembly is the piece the scoreboard depends on.
//------------------------------------------------------------------------------

`ifndef MESHLINK_MONITOR_SV
`define MESHLINK_MONITOR_SV

class meshlink_monitor extends uvm_monitor;

  `uvm_component_utils(meshlink_monitor)

  virtual meshlink_if vif;
  uvm_analysis_port #(meshlink_seq_item) ap;

  function new(string name = "meshlink_monitor", uvm_component parent = null);
    super.new(name, parent);
    ap = new("ap", this);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual meshlink_if)::get(this, "", "vif", vif))
      `uvm_fatal("MESHLINK_MON", "virtual interface must be set via uvm_config_db")
  endfunction

  task run_phase(uvm_phase phase);
    wait (vif.resetn === 1'b1);
    fork
      collect_responses();
    join_none
  endtask

  // ------------------------------------------------------------------
  // collect_responses: response HEAD carries opcode/tag/status/size, an
  // optional EXT beat carries the upper address bits (echoed back by the
  // DUT for logging/debug), and any BODY/TAIL beats carry read or atomic
  // result data. A response with zero data beats (e.g. a posted-write
  // acknowledgement) closes on its HEAD beat.
  // ------------------------------------------------------------------
  task collect_responses();
    forever begin
      meshlink_seq_item item;
      bit [63:0] head_word;
      bit        head_seen;
      int unsigned data_idx;
      bit        packet_done;

      head_seen   = 1'b0;
      data_idx    = 0;
      packet_done = 1'b0;
      item = meshlink_seq_item::type_id::create("mon_item");
      item.is_response = 1'b1;

      while (!packet_done) begin
        @(posedge vif.clk);
        if (vif.rsp_beat_accepted()) begin
          case (vif.rsp_frame)
            ML_FRAME_HEAD: begin
              head_word = vif.rsp_data;
              unpack_header(head_word, item);
              head_seen = 1'b1;
            end
            ML_FRAME_BODY, ML_FRAME_TAIL: begin
              if (!head_seen) begin
                `uvm_error("MESHLINK_MON", "observed BODY/TAIL response beat with no prior HEAD")
              end else if (item.use_ext_addr_beat_pending) begin
                // First non-HEAD beat after a HEAD that flagged an
                // extended address is the EXT beat, not data.
                item.addr[63:36] = vif.rsp_data[27:0];
                item.use_ext_addr_beat_pending = 1'b0;
              end else begin
                item.data[data_idx] = vif.rsp_data;
                data_idx++;
              end

              if (vif.rsp_frame == ML_FRAME_TAIL)
                packet_done = 1'b1;
            end
            default: ; // IDLE: nothing to do
          endcase
        end
      end

      item.burst_len = (data_idx == 0) ? 1 : data_idx;
      `uvm_info("MESHLINK_MON",
                $sformatf("captured response: %s", item.convert2string()),
                UVM_HIGH)
      ap.write(item);
    end
  endtask

  // Response HEAD beat layout (64 bits, distinct from - but analogous to -
  // the request HEAD layout in meshlink_driver::pack_header):
  //   [63:56] opcode   [55:48] tag       [47:44] size (2 bits used)
  //   [43]    posted   [42]    ext_addr_follows   [41:40] status
  //   [39:36] reserved [35:0]  addr[35:0]
  function void unpack_header(bit [63:0] hdr, meshlink_seq_item item);
    item.opcode                    = meshlink_opcode_e'(hdr[59:56]);
    item.tag                       = hdr[55:48];
    item.size                      = meshlink_size_e'(hdr[45:44]);
    item.posted                    = hdr[43];
    item.use_ext_addr_beat_pending = hdr[42];
    item.status                    = meshlink_status_e'(hdr[41:40]);
    item.addr                      = {28'h0, hdr[35:0]};
  endfunction

endclass : meshlink_monitor

`endif // MESHLINK_MONITOR_SV
