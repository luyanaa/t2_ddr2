// ========== Copyright Header Begin ==========================================
//
// dimm_shim.v -- GPL-2.0 derivative binding for iverilog.
//
// fbdimm_DIMMx4 instantiates 18x `dimm`. The original dimm.v cannot run
// under iverilog (VCS PLI store), so this shim provides a `dimm` module
// with the exact port list that forwards everything to the CAM-backed
// dimm_iverilog. Compile dimm_shim.v + dimm_iverilog.v INSTEAD of dimm.v.
//
// ========== Copyright Header End ============================================
`timescale 1ps/1ps

module dimm(// inputs
	clk, cs, ras, cas, we, ba, addr, cs_sel,
	// inouts
	dataq, ecc, dqs, dm_rdqs
	);

   parameter addr_width=17,
`ifdef DRAM_BANK_BITS2
             bank_width=2,
`else
             bank_width=3,
`endif
	     dqs_width=1;

   input [2:0]             clk;
   input [1:0]		   cs;
   input                   ras, cas, we;
   input [(bank_width-1):0] ba;
   input [(addr_width-1):0] addr;
   input [7:0]		   cs_sel;

`ifdef X4
   inout [3:0] dataq;
`endif
`ifdef X8
   inout [7:0] dataq;
`endif
   inout [7:0] 		   ecc;
   inout [(dqs_width-1):0]  dqs, dm_rdqs;

   dimm_iverilog #(.addr_width(addr_width), .bank_width(bank_width),
                   .dqs_width(dqs_width)) core (
      .clk(clk), .cs(cs), .ras(ras), .cas(cas), .we(we),
      .ba(ba), .addr(addr), .cs_sel(cs_sel),
      .dataq(dataq), .ecc(ecc), .dqs(dqs), .dm_rdqs(dm_rdqs)
   );

endmodule
