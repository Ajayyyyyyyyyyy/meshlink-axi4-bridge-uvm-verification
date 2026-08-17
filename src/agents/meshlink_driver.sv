//------------------------------------------------------------------------------
// meshlink_driver.sv
//
// Drives meshlink_seq_item transactions onto the requester channel of
// meshlink_if, beat by beat, according to the invented HEAD/EXT/BODY/TAIL
// framing.
//
// The interesting architectural point (mirrors real-world hand-written
// protocol VIP methodology): for anything that returns data - a plain READ
// or one of the atomic read-modify-write opcodes - the driver registers the
// *expected* result with the scoreboard via expect_read() BEFORE it drives
// a single beat of the transaction onto the bus. This lets the scoreboard
// snapshot shadow-memory state (the pre-operation value) at the correct
// point in time, ahead of any DUT activity, so a fast or reordering DUT can
// never race the reference model.
//
// After a WRITE or atomic beat sequence has actually been driven, the
// driver updates its own shadow memory model via update_memory() so that
// subsequent expect_read() calls see a consistent, up-to-date reference.
//------------------------------------------------------------------------------

`ifndef MESHLINK_DRIVER_SV
`define MESHLINK_DRIVER_SV

class meshlink_driver extends uvm_driver #(meshlink_seq_item);

  `uvm_component_utils(meshlink_driver)

  virtual meshlink_if vif;
  meshlink_scoreboard  scoreboard;

  function new(string name = "meshlink_driver", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual meshlink_if)::get(this, "", "vif", vif))
      `uvm_fatal("MESHLINK_DRV", "virtual interface must be set via uvm_config_db")

    // The scoreboard handle is pushed down from the environment so the
    // driver can pre-register expected results ahead of driving the bus -
    // the same wiring pattern used to let a driver capture "before" state
    // for a scoreboard that checks read-modify-write results.
    if (!uvm_config_db#(meshlink_scoreboard)::get(this, "", "scoreboard", scoreboard))
      `uvm_fatal("MESHLINK_DRV", "scoreboard handle must be set via uvm_config_db")
  endfunction

  task run_phase(uvm_phase phase);
    // Idle the bus and wait for reset to deassert before driving anything.
    vif.req_valid <= 1'b0;
    vif.req_frame <= ML_FRAME_IDLE;
    vif.req_data  <= '0;
    vif.rsp_ready <= 1'b1; // driver agent always ready to sink responses

    wait (vif.resetn === 1'b1);

    forever begin
      seq_item_port.get_next_item(req);
      drive_item(req);
      seq_item_port.item_done();
    end
  endtask

  // ------------------------------------------------------------------
  // drive_item: the core per-transaction sequencing.
  //
  // The outbound beat sequence for a request is always:
  //   HEAD, [EXT], [DATA x burst_len for write-like ops]
  // Exactly one beat - whichever is driven last - carries the TAIL frame,
  // closing the packet. A plain READ therefore terminates on its HEAD beat
  // (or its EXT beat, if a 64-bit address is in play), since it carries no
  // outbound operand data of its own.
  // ------------------------------------------------------------------
  task drive_item(meshlink_seq_item item);
    bit [63:0] words[$];
    int unsigned n_data_beats;

    if (item.is_read_like()) begin
      // Pre-register the expectation (and, for atomics, snapshot the
      // pre-operation shadow value) BEFORE any beat hits the interface.
      scoreboard.expect_read(item);
    end

    n_data_beats = item.is_write_like() ? item.burst_len : 0;

    words.push_back(pack_header(item));
    if (item.use_ext_addr)
      words.push_back({28'h0, item.addr[63:36]});
    for (int unsigned i = 0; i < n_data_beats; i++)
      words.push_back(item.data[i]);

    for (int unsigned i = 0; i < words.size(); i++) begin
      meshlink_frame_e frame;
      if (i == words.size() - 1)
        frame = ML_FRAME_TAIL;
      else if (i == 0)
        frame = ML_FRAME_HEAD;
      else
        frame = ML_FRAME_BODY;

      drive_beat(frame, words[i]);
    end

    // Shadow memory is only updated for transactions that actually mutate
    // memory, and only after the beats represent a committed operation.
    if (item.is_write_like())
      scoreboard.update_memory(item);
  endtask

  task drive_beat(meshlink_frame_e frame, bit [63:0] word);
    @(posedge vif.clk);
    vif.req_valid <= 1'b1;
    vif.req_frame <= frame;
    vif.req_data  <= word;
    wait_for_accept();
  endtask

  function bit [63:0] pack_header(meshlink_seq_item item);
    bit [63:0] hdr;
    hdr = '0;
    hdr[63:56] = {4'h0, item.opcode};
    hdr[55:48] = item.tag;
    hdr[47:44] = {2'b00, item.size};
    hdr[43]    = item.posted;
    hdr[42:39] = item.burst_len - 1; // encode 1-8 as 0-7
    hdr[38:36] = 3'b000;             // reserved
    hdr[35:0]  = item.addr[35:0];
    return hdr;
  endfunction

  task wait_for_accept();
    // Hold the beat stable until the DUT asserts ready, then drop valid.
    while (!(vif.req_valid === 1'b1 && vif.req_ready === 1'b1)) begin
      @(posedge vif.clk);
    end
    vif.req_valid <= 1'b0;
    vif.req_frame <= ML_FRAME_IDLE;
  endtask

endclass : meshlink_driver

`endif // MESHLINK_DRIVER_SV
