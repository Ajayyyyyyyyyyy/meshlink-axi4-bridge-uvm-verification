//------------------------------------------------------------------------------
// meshlink_seq_item.sv
//
// Transaction-level representation of a single MeshLink request/response.
// This is the payload passed between sequences, driver, monitor and
// scoreboard. Field layout is an original invention for this project and
// does not correspond to any real-world protocol encoding.
//
// Packet framing (see meshlink_if.sv for the beat-level signals):
//   HEAD beat  : opcode / tag / size / posted / burst_len / addr[35:0]
//   EXT beat   : optional, present when use_ext_addr == 1. Carries the
//                upper address bits addr[63:36] for large-address systems.
//   BODY beats : 0..7 intermediate data beats (write/atomic operand data,
//                or read/atomic-response data)
//   TAIL beat  : final data beat (or, for zero-data-beat transactions, a
//                lone status/response beat)
//------------------------------------------------------------------------------

`ifndef MESHLINK_SEQ_ITEM_SV
`define MESHLINK_SEQ_ITEM_SV

// Addressing granularity swept by the alignment tests.
typedef enum logic [1:0] {
  ML_SIZE_BYTE = 2'b00,
  ML_SIZE_HALF = 2'b01,
  ML_SIZE_WORD = 2'b10,
  ML_SIZE_DWORD = 2'b11
} meshlink_size_e;

// Opcode encoding: plain read/write plus the read-modify-write atomic set.
// Values are original to this project.
typedef enum logic [3:0] {
  ML_OP_READ  = 4'h0,
  ML_OP_WRITE = 4'h1,
  ML_OP_ADD   = 4'h2,
  ML_OP_XOR   = 4'h3,
  ML_OP_OR    = 4'h4,
  ML_OP_AND   = 4'h5,
  ML_OP_MIN   = 4'h6,
  ML_OP_MAX   = 4'h7,
  ML_OP_SWAP  = 4'h8
} meshlink_opcode_e;

// Response status carried back on rsp channel HEAD beats.
typedef enum logic [1:0] {
  ML_STATUS_OKAY  = 2'b00,
  ML_STATUS_ERROR = 2'b01
} meshlink_status_e;

localparam int ML_MAX_BEATS = 8;

class meshlink_seq_item extends uvm_sequence_item;

  // ---- Header fields --------------------------------------------------
  rand meshlink_opcode_e opcode;
  rand bit [63:0]        addr;
  rand meshlink_size_e   size;          // addressing granularity
  rand bit               posted;        // 1 = posted write, no response expected
  rand int unsigned      burst_len;     // number of data beats, 1-8
  rand bit [7:0]         tag;           // transaction identifier
  bit                    use_ext_addr;  // derived: addr[63:36] != 0

  // ---- Payload ----------------------------------------------------------
  // For WRITE / atomic ops: operand data driven beat-by-beat by requester.
  // For READ / atomic ops on the response side: data returned by the DUT.
  rand bit [63:0] data[ML_MAX_BEATS];

  // ---- Response-only fields (populated by monitor on rsp transactions) --
  meshlink_status_e status;
  bit                is_response;
  // Scratch flag used only while the monitor is mid-reassembly of a
  // response packet: set by unpack_header() when the HEAD beat indicates
  // an EXT beat follows, cleared once that EXT beat has been consumed.
  bit                use_ext_addr_beat_pending;

  `uvm_object_utils_begin(meshlink_seq_item)
    `uvm_field_enum(meshlink_opcode_e, opcode, UVM_ALL_ON)
    `uvm_field_int(addr, UVM_ALL_ON)
    `uvm_field_enum(meshlink_size_e, size, UVM_ALL_ON)
    `uvm_field_int(posted, UVM_ALL_ON)
    `uvm_field_int(burst_len, UVM_ALL_ON)
    `uvm_field_int(tag, UVM_ALL_ON)
    `uvm_field_int(use_ext_addr, UVM_ALL_ON)
    `uvm_field_sarray_int(data, UVM_ALL_ON)
    `uvm_field_enum(meshlink_status_e, status, UVM_ALL_ON)
    `uvm_field_int(is_response, UVM_ALL_ON)
  `uvm_object_utils_end

  function new(string name = "meshlink_seq_item");
    super.new(name);
  endfunction

  constraint c_burst_len_range {
    burst_len inside {[1:8]};
  }

  constraint c_atomics_are_single_beat {
    // Every invented atomic opcode operates on exactly one data element,
    // mirroring a typical read-modify-write primitive.
    (is_atomic()) -> (burst_len == 1);
  }

  constraint c_read_no_operand_needed {
    (opcode == ML_OP_READ) -> (burst_len inside {[1:8]});
  }

  function bit is_atomic();
    return opcode inside {ML_OP_ADD, ML_OP_XOR, ML_OP_OR, ML_OP_AND,
                           ML_OP_MIN, ML_OP_MAX, ML_OP_SWAP};
  endfunction

  function bit is_read_like();
    // Reads and atomics both return data and both need pre-registration
    // with the scoreboard before the beats are driven.
    return (opcode == ML_OP_READ) || is_atomic();
  endfunction

  function bit is_write_like();
    return (opcode == ML_OP_WRITE) || is_atomic();
  endfunction

  // Number of bytes touched by a single beat at this addressing granularity.
  function int unsigned bytes_per_beat();
    case (size)
      ML_SIZE_BYTE:  return 1;
      ML_SIZE_HALF:  return 2;
      ML_SIZE_WORD:  return 4;
      ML_SIZE_DWORD: return 8;
      default:       return 8;
    endcase
  endfunction

  function void post_randomize();
    use_ext_addr = (addr[63:36] != '0);
  endfunction

  function string convert2string();
    return $sformatf(
      "tag=0x%0h opcode=%s addr=0x%0h size=%s posted=%0b burst_len=%0d status=%s resp=%0b",
      tag, opcode.name(), addr, size.name(), posted, burst_len, status.name(), is_response);
  endfunction

endclass : meshlink_seq_item

`endif // MESHLINK_SEQ_ITEM_SV
