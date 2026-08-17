//------------------------------------------------------------------------------
// meshlink_scoreboard.sv
//
// Reference-model scoreboard for the MeshLink2AXI environment. This is the
// centerpiece of the verification environment: a byte-addressable shadow
// memory model plus a pre-registration flow that lets the driver capture
// "before the operation" state for atomic read-modify-write opcodes ahead
// of the actual bus activity.
//
// Flow:
//   1. meshlink_driver calls expect_read() BEFORE driving a READ or atomic
//      transaction's beats. This snapshots the current shadow-memory value
//      at the target address(es) - the value that the DUT is expected to
//      return for atomics is the PRE-operation value.
//   2. meshlink_driver calls update_memory() AFTER driving a WRITE or
//      atomic transaction's beats, applying the write value or the
//      computed read-modify-write result to shadow memory.
//   3. meshlink_monitor calls write() (via the analysis export) whenever it
//      reassembles a complete DUT response, and the scoreboard compares the
//      DUT's returned data against the previously pre-registered
//      expectation, tracking pass/fail counts.
//------------------------------------------------------------------------------

`ifndef MESHLINK_SCOREBOARD_SV
`define MESHLINK_SCOREBOARD_SV

class meshlink_scoreboard extends uvm_component;

  `uvm_component_utils(meshlink_scoreboard)

  // Analysis export the monitor connects to; write() below is the checker.
  uvm_analysis_imp #(meshlink_seq_item, meshlink_scoreboard) rsp_export;

  // Byte-addressable shadow memory. Sparse associative array - unwritten
  // locations read back as zero, matching a freshly reset memory backing
  // the AXI side of the DUT.
  protected bit [7:0] shadow_mem[bit [63:0]];

  // One pre-registered expectation per outstanding tag. A real environment
  // would also bound the number of outstanding transactions; this model
  // keeps it simple since MeshLink here is a single in-order channel.
  typedef struct {
    meshlink_opcode_e opcode;
    bit [63:0]         addr;
    meshlink_size_e    size;
    int unsigned       burst_len;
    bit [63:0]         expected_data[ML_MAX_BEATS];
    bit                posted;
  } expected_entry_t;

  protected expected_entry_t expected_q[bit [7:0]];

  int unsigned pass_count;
  int unsigned fail_count;
  int unsigned posted_ack_count;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    rsp_export = new("rsp_export", this);
  endfunction

  // ------------------------------------------------------------------
  // expect_read: pre-register the expected result of a READ or atomic
  // transaction. Must be called BEFORE the corresponding beats are driven
  // so the "pre" snapshot genuinely precedes the operation.
  // ------------------------------------------------------------------
  function void expect_read(meshlink_seq_item item);
    expected_entry_t e;
    bit [63:0] beat_addr;
    int unsigned stride;

    e.opcode    = item.opcode;
    e.addr      = item.addr;
    e.size      = item.size;
    e.burst_len = item.burst_len;
    e.posted    = item.posted;
    stride      = item.bytes_per_beat();

    for (int unsigned i = 0; i < item.burst_len; i++) begin
      beat_addr = item.addr + (i * stride);
      // For both plain reads and every atomic opcode, the value the DUT
      // must return is the memory content immediately BEFORE this
      // operation is applied - captured here, ahead of any bus activity.
      e.expected_data[i] = read_shadow(beat_addr, item.size);
    end

    if (expected_q.exists(item.tag))
      `uvm_error("MESHLINK_SB",
                 $sformatf("tag 0x%0h already has an outstanding expectation - tag reuse before response arrived",
                           item.tag))

    expected_q[item.tag] = e;
    `uvm_info("MESHLINK_SB",
              $sformatf("registered expectation for %s", item.convert2string()),
              UVM_HIGH)
  endfunction

  // ------------------------------------------------------------------
  // update_memory: apply a WRITE or atomic read-modify-write to shadow
  // memory. Must be called AFTER the corresponding beats have been driven,
  // representing the operation actually committing.
  // ------------------------------------------------------------------
  function void update_memory(meshlink_seq_item item);
    bit [63:0] beat_addr;
    bit [63:0] pre_val;
    bit [63:0] new_val;
    int unsigned stride;

    stride = item.bytes_per_beat();

    for (int unsigned i = 0; i < item.burst_len; i++) begin
      beat_addr = item.addr + (i * stride);
      pre_val   = read_shadow(beat_addr, item.size);
      new_val   = apply_op(item.opcode, pre_val, item.data[i]);
      write_shadow(beat_addr, item.size, new_val);
    end
  endfunction

  // ------------------------------------------------------------------
  // apply_op: the actual read-modify-write arithmetic for every invented
  // atomic opcode, plus plain WRITE (operand simply replaces memory).
  // MIN/MAX are treated as signed 64-bit comparisons; every other opcode
  // is a straightforward bitwise/arithmetic combine.
  // ------------------------------------------------------------------
  function bit [63:0] apply_op(meshlink_opcode_e opcode, bit [63:0] pre_val, bit [63:0] operand);
    case (opcode)
      ML_OP_WRITE: return operand;
      ML_OP_ADD:   return pre_val + operand;
      ML_OP_XOR:   return pre_val ^ operand;
      ML_OP_OR:    return pre_val | operand;
      ML_OP_AND:   return pre_val & operand;
      ML_OP_MIN:   return ($signed(pre_val) < $signed(operand)) ? pre_val : operand;
      ML_OP_MAX:   return ($signed(pre_val) > $signed(operand)) ? pre_val : operand;
      ML_OP_SWAP:  return operand;
      default: begin
        `uvm_error("MESHLINK_SB", $sformatf("apply_op called with non-mutating opcode %s", opcode.name()))
        return pre_val;
      end
    endcase
  endfunction

  // ------------------------------------------------------------------
  // write: uvm_analysis_imp callback invoked by the monitor for every
  // reassembled DUT response. Looks up the pre-registered expectation by
  // tag and checks returned data, then retires the expectation.
  // ------------------------------------------------------------------
  function void write(meshlink_seq_item item);
    expected_entry_t e;
    bit               match;

    if (item.posted) begin
      // Posted writes generate no data response to check against; the
      // DUT is not required to acknowledge them at all in this model.
      posted_ack_count++;
      return;
    end

    if (!expected_q.exists(item.tag)) begin
      `uvm_error("MESHLINK_SB",
                 $sformatf("received response for tag 0x%0h with no outstanding expectation: %s",
                           item.tag, item.convert2string()))
      fail_count++;
      return;
    end

    e = expected_q[item.tag];
    expected_q.delete(item.tag);

    if (item.status != ML_STATUS_OKAY) begin
      `uvm_error("MESHLINK_SB",
                 $sformatf("tag 0x%0h completed with non-OKAY status (%s)", item.tag, item.status.name()))
      fail_count++;
      return;
    end

    if (item.burst_len != e.burst_len) begin
      `uvm_error("MESHLINK_SB",
                 $sformatf("tag 0x%0h burst_len mismatch: expected %0d, got %0d",
                           item.tag, e.burst_len, item.burst_len))
      fail_count++;
      return;
    end

    match = 1'b1;
    for (int unsigned i = 0; i < e.burst_len; i++) begin
      if (item.data[i] !== e.expected_data[i]) begin
        `uvm_error("MESHLINK_SB",
                   $sformatf("tag 0x%0h beat %0d data mismatch: expected 0x%0h, got 0x%0h (opcode=%s addr=0x%0h)",
                             item.tag, i, e.expected_data[i], item.data[i], e.opcode.name(), e.addr))
        match = 1'b0;
      end
    end

    if (match) begin
      pass_count++;
      `uvm_info("MESHLINK_SB",
                $sformatf("tag 0x%0h PASS (opcode=%s addr=0x%0h beats=%0d)",
                          item.tag, e.opcode.name(), e.addr, e.burst_len),
                UVM_MEDIUM)
    end else begin
      fail_count++;
    end
  endfunction

  // ------------------------------------------------------------------
  // Shadow memory helpers - little-endian byte packing, arbitrary
  // sub-word / sub-doubleword alignment supported since addresses are not
  // rounded before indexing shadow_mem.
  // ------------------------------------------------------------------
  protected function bit [63:0] read_shadow(bit [63:0] addr, meshlink_size_e size);
    int unsigned nbytes;
    bit [63:0] val;
    nbytes = size_to_bytes(size);
    val = '0;
    for (int unsigned b = 0; b < nbytes; b++) begin
      bit [63:0] byte_addr = addr + b;
      val[b*8 +: 8] = shadow_mem.exists(byte_addr) ? shadow_mem[byte_addr] : 8'h00;
    end
    return val;
  endfunction

  protected function void write_shadow(bit [63:0] addr, meshlink_size_e size, bit [63:0] val);
    int unsigned nbytes;
    nbytes = size_to_bytes(size);
    for (int unsigned b = 0; b < nbytes; b++) begin
      shadow_mem[addr + b] = val[b*8 +: 8];
    end
  endfunction

  protected function int unsigned size_to_bytes(meshlink_size_e size);
    case (size)
      ML_SIZE_BYTE:  return 1;
      ML_SIZE_HALF:  return 2;
      ML_SIZE_WORD:  return 4;
      ML_SIZE_DWORD: return 8;
      default:       return 8;
    endcase
  endfunction

  // Convenience for tests/sequences that want to pre-load memory content
  // (e.g. so a read-back test has known non-zero data to verify against).
  function void backdoor_write(bit [63:0] addr, bit [7:0] byte_val);
    shadow_mem[addr] = byte_val;
  endfunction

  function void report_phase(uvm_phase phase);
    super.report_phase(phase);
    `uvm_info("MESHLINK_SB",
              $sformatf("SCOREBOARD SUMMARY: pass=%0d fail=%0d posted_acks=%0d outstanding=%0d",
                        pass_count, fail_count, posted_ack_count, expected_q.num()),
              UVM_LOW)
    if (fail_count != 0)
      `uvm_error("MESHLINK_SB", $sformatf("%0d checks FAILED", fail_count))
    if (expected_q.num() != 0)
      `uvm_warning("MESHLINK_SB",
                    $sformatf("%0d expectation(s) never received a response", expected_q.num()))
  endfunction

endclass : meshlink_scoreboard

`endif // MESHLINK_SCOREBOARD_SV
