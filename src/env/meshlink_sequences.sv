//------------------------------------------------------------------------------
// meshlink_sequences.sv
//
// Sequence library for the MeshLink2AXI environment. This is a curated
// excerpt: the burst-length sweep, addressing-granularity sweep, and atomic
// -ops sequences are omitted here (see the README for what they covered —
// the arithmetic they exercise is still fully visible in
// meshlink_scoreboard.sv, which is unchanged).
//------------------------------------------------------------------------------

`ifndef MESHLINK_SEQUENCES_SV
`define MESHLINK_SEQUENCES_SV

//------------------------------------------------------------------------------
// meshlink_base_sequence: shared helpers for building/sending items.
//------------------------------------------------------------------------------
class meshlink_base_sequence extends uvm_sequence #(meshlink_seq_item);

  `uvm_object_utils(meshlink_base_sequence)

  function new(string name = "meshlink_base_sequence");
    super.new(name);
  endfunction

  // Build a fully-specified item without going through randomize()'s
  // constraint solver, useful when the sequence wants exact control over
  // every field (address sweeps, specific opcodes, specific data).
  protected function meshlink_seq_item make_item(
      meshlink_opcode_e opcode,
      bit [63:0]         addr,
      meshlink_size_e     size,
      int unsigned        burst_len,
      bit                 posted,
      bit [7:0]           tag
  );
    meshlink_seq_item item = meshlink_seq_item::type_id::create("item");
    item.opcode    = opcode;
    item.addr      = addr;
    item.size      = size;
    item.burst_len = burst_len;
    item.posted    = posted;
    item.tag       = tag;
    item.use_ext_addr = (addr[63:36] != '0);
    for (int unsigned i = 0; i < burst_len; i++)
      item.data[i] = $urandom_range(64'hFFFF_FFFF_FFFF_FFFF, 0);
    return item;
  endfunction

endclass : meshlink_base_sequence


//------------------------------------------------------------------------------
// meshlink_write_readback_seq
//   Issues a non-posted WRITE to a target address, then a READ of the same
//   address, and relies on the scoreboard to confirm the read returns
//   exactly what was written.
//------------------------------------------------------------------------------
class meshlink_write_readback_seq extends meshlink_base_sequence;

  `uvm_object_utils(meshlink_write_readback_seq)

  rand bit [63:0] addr;
  rand bit [63:0] wdata;

  constraint c_addr_word_aligned { addr[1:0] == 2'b00; }

  function new(string name = "meshlink_write_readback_seq");
    super.new(name);
  endfunction

  task body();
    meshlink_seq_item wr_item;
    meshlink_seq_item rd_item;

    wr_item = make_item(ML_OP_WRITE, addr, ML_SIZE_WORD, 1, 1'b0, 8'h10);
    wr_item.data[0] = wdata;
    start_item(wr_item);
    finish_item(wr_item);

    rd_item = make_item(ML_OP_READ, addr, ML_SIZE_WORD, 1, 1'b0, 8'h11);
    start_item(rd_item);
    finish_item(rd_item);
  endtask

endclass : meshlink_write_readback_seq

`endif // MESHLINK_SEQUENCES_SV
