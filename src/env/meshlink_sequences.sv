//------------------------------------------------------------------------------
// meshlink_sequences.sv
//
// Sequence library for the MeshLink2AXI environment. Each sequence targets
// a specific piece of functional coverage called out in the README's
// "What's Verified" section.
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


//------------------------------------------------------------------------------
// meshlink_burst_read_sweep_seq
//   Sweeps burst length from 1 to 8 beats, at both a naturally aligned and
//   a deliberately unaligned base address, for each length.
//------------------------------------------------------------------------------
class meshlink_burst_read_sweep_seq extends meshlink_base_sequence;

  `uvm_object_utils(meshlink_burst_read_sweep_seq)

  rand bit [63:0] base_addr;

  function new(string name = "meshlink_burst_read_sweep_seq");
    super.new(name);
  endfunction

  task body();
    bit [7:0] tag = 8'h20;

    for (int unsigned len = 1; len <= 8; len++) begin
      bit [63:0] aligned_addr;
      bit [63:0] unaligned_addr;
      meshlink_seq_item aligned_item;
      meshlink_seq_item unaligned_item;

      aligned_addr   = {base_addr[63:3], 3'b000};           // doubleword aligned
      unaligned_addr = aligned_addr + 64'h3;                // deliberately unaligned

      aligned_item = make_item(ML_OP_READ, aligned_addr, ML_SIZE_DWORD, len, 1'b0, tag);
      start_item(aligned_item);
      finish_item(aligned_item);
      tag++;

      unaligned_item = make_item(ML_OP_READ, unaligned_addr, ML_SIZE_BYTE, len, 1'b0, tag);
      start_item(unaligned_item);
      finish_item(unaligned_item);
      tag++;
    end
  endtask

endclass : meshlink_burst_read_sweep_seq


//------------------------------------------------------------------------------
// meshlink_addr_granularity_seq
//   For each addressing granularity (byte/halfword/word/doubleword), issues
//   a write followed by a read-back at every valid sub-word byte offset
//   within a doubleword, exercising every alignment MeshLink can address.
//------------------------------------------------------------------------------
class meshlink_addr_granularity_seq extends meshlink_base_sequence;

  `uvm_object_utils(meshlink_addr_granularity_seq)

  rand bit [63:0] base_addr;

  constraint c_dword_aligned_base { base_addr[2:0] == 3'b000; }

  function new(string name = "meshlink_addr_granularity_seq");
    super.new(name);
  endfunction

  task body();
    meshlink_size_e sizes[4] = '{ML_SIZE_BYTE, ML_SIZE_HALF, ML_SIZE_WORD, ML_SIZE_DWORD};
    bit [7:0] tag = 8'h40;

    foreach (sizes[s]) begin
      meshlink_size_e size = sizes[s];
      int unsigned stride  = size_bytes(size);

      // Every legal offset for this granularity within one doubleword.
      for (int unsigned off = 0; off + stride <= 8; off += stride) begin
        bit [63:0] target_addr = base_addr + off;
        meshlink_seq_item wr_item;
        meshlink_seq_item rd_item;

        wr_item = make_item(ML_OP_WRITE, target_addr, size, 1, 1'b0, tag);
        start_item(wr_item);
        finish_item(wr_item);
        tag++;

        rd_item = make_item(ML_OP_READ, target_addr, size, 1, 1'b0, tag);
        start_item(rd_item);
        finish_item(rd_item);
        tag++;
      end
    end
  endtask

  function int unsigned size_bytes(meshlink_size_e size);
    case (size)
      ML_SIZE_BYTE:  return 1;
      ML_SIZE_HALF:  return 2;
      ML_SIZE_WORD:  return 4;
      ML_SIZE_DWORD: return 8;
      default:       return 8;
    endcase
  endfunction

endclass : meshlink_addr_granularity_seq


//------------------------------------------------------------------------------
// meshlink_atomic_ops_seq
//   Exercises every invented atomic opcode (ADD, XOR, OR_OP/AND_OP, MIN,
//   MAX, SWAP) against a common target address, with distinct operands so
//   each opcode's arithmetic is uniquely exercised.
//------------------------------------------------------------------------------
class meshlink_atomic_ops_seq extends meshlink_base_sequence;

  `uvm_object_utils(meshlink_atomic_ops_seq)

  rand bit [63:0] addr;

  constraint c_dword_aligned { addr[2:0] == 3'b000; }

  function new(string name = "meshlink_atomic_ops_seq");
    super.new(name);
  endfunction

  task body();
    meshlink_opcode_e opcodes[7] = '{ML_OP_ADD, ML_OP_XOR, ML_OP_OR, ML_OP_AND,
                                      ML_OP_MIN, ML_OP_MAX, ML_OP_SWAP};
    bit [7:0] tag = 8'h60;

    // Seed memory with a known value first so every atomic op has a
    // predictable, non-zero starting point.
    begin
      meshlink_seq_item seed_item = make_item(ML_OP_WRITE, addr, ML_SIZE_DWORD, 1, 1'b0, tag);
      seed_item.data[0] = 64'h0000_0000_0000_00FF;
      start_item(seed_item);
      finish_item(seed_item);
      tag++;
    end

    foreach (opcodes[i]) begin
      meshlink_seq_item atomic_item;
      atomic_item = make_item(opcodes[i], addr, ML_SIZE_DWORD, 1, 1'b0, tag);
      atomic_item.data[0] = 64'h0000_0000_0000_000F + i; // distinct operand per opcode
      start_item(atomic_item);
      finish_item(atomic_item);
      tag++;
    end
  endtask

endclass : meshlink_atomic_ops_seq

`endif // MESHLINK_SEQUENCES_SV
