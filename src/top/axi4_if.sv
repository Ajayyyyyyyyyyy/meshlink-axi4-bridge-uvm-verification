//------------------------------------------------------------------------------
// axi4_if.sv
//
// Generic AXI4 interface stub for the memory-mapped side of the
// MeshLink2AXI bridge. Signal names follow the standard AMBA AXI4 naming
// convention (AW/W/B/AR/R channels) - this is the public ARM AMBA
// specification, not proprietary to any project. Only the channel widths
// used by this testbench are parameterized; the DUT stub in
// meshlink2axi_dut_stub.sv terminates this interface, since the real
// MeshLink2AXI RTL is not included in this portfolio repository.
//------------------------------------------------------------------------------

`ifndef AXI4_IF_SV
`define AXI4_IF_SV

interface axi4_if #(
  parameter int ADDR_WIDTH = 64,
  parameter int DATA_WIDTH = 64,
  parameter int ID_WIDTH   = 4
) (
  input logic clk,
  input logic resetn
);

  // Write address channel
  logic [ID_WIDTH-1:0]   awid;
  logic [ADDR_WIDTH-1:0] awaddr;
  logic [7:0]             awlen;
  logic [2:0]             awsize;
  logic [1:0]             awburst;
  logic                   awvalid;
  logic                   awready;

  // Write data channel
  logic [DATA_WIDTH-1:0]     wdata;
  logic [(DATA_WIDTH/8)-1:0] wstrb;
  logic                      wlast;
  logic                      wvalid;
  logic                      wready;

  // Write response channel
  logic [ID_WIDTH-1:0] bid;
  logic [1:0]           bresp;
  logic                  bvalid;
  logic                  bready;

  // Read address channel
  logic [ID_WIDTH-1:0]   arid;
  logic [ADDR_WIDTH-1:0] araddr;
  logic [7:0]             arlen;
  logic [2:0]             arsize;
  logic [1:0]             arburst;
  logic                   arvalid;
  logic                   arready;

  // Read data channel
  logic [ID_WIDTH-1:0]   rid;
  logic [DATA_WIDTH-1:0] rdata;
  logic [1:0]              rresp;
  logic                    rlast;
  logic                    rvalid;
  logic                    rready;

  modport master_mp (
    input  clk, resetn,
    output awid, awaddr, awlen, awsize, awburst, awvalid,
    input  awready,
    output wdata, wstrb, wlast, wvalid,
    input  wready,
    input  bid, bresp, bvalid,
    output bready,
    output arid, araddr, arlen, arsize, arburst, arvalid,
    input  arready,
    input  rid, rdata, rresp, rlast, rvalid,
    output rready
  );

  modport slave_mp (
    input  clk, resetn,
    input  awid, awaddr, awlen, awsize, awburst, awvalid,
    output awready,
    input  wdata, wstrb, wlast, wvalid,
    output wready,
    output bid, bresp, bvalid,
    input  bready,
    input  arid, araddr, arlen, arsize, arburst, arvalid,
    output arready,
    output rid, rdata, rresp, rlast, rvalid,
    input  rready
  );

endinterface : axi4_if

`endif // AXI4_IF_SV
