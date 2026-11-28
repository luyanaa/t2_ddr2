// ========== Copyright Header Begin ==========================================
//
// tb_fbdimm_smoke.v -- smoke test for fbdimm_DIMMx4 wired to the CAM-backed
// dimm (GPL-2.0). Exercises ONE rank (rank 0, U00 on DQ[3:0]) of the
// 18-rank FBDIMM DDR2 channel wrapper: pseudo-MRS setup -> ACT -> WRITE ->
// READ, checking that the wrapper's per-rank bCS decode and DQ/DQS wiring
// reach the CAM store correctly. GPL-2.0 derivative.
//
// Compile:  iverilog -g2005 -DX4 -o tb tb_fbdimm_smoke.v \
//             ../model_verilog/mem/dram/fbdimm_DIMMx4.v \
//             ../model_verilog/mem/dram/dimm_shim.v \
//             ../model_verilog/mem/dram/dimm_iverilog.v
//
// ========== Copyright Header End ============================================
`timescale 1ps/1ps

module tb_fbdimm_smoke;

   reg         CK, bCK;
   reg [17:0]  CKE;
   reg [17:0]  bCS, bRAS, bCAS, bWE;
   reg [2:0]   BA;
   reg [16:0]  Addr;
   reg [17:0]  ODT;
   reg [7:0]   CS_SEL;
   reg         l0state;

   wire [63:0] DQ;
   wire [7:0]  CB;
   wire [8:0]  DQS, bDQS, DM_RDQS, bRDQS;
   wire [17:0] term;

   // host drives rank-0 data nibble + strobe during writes
   reg        drv_oe;
   reg        drv_dqs_oe;
   reg        drv_dqs;
   reg [3:0]  drv_dq;
   assign DQ[3:0] = drv_oe ? drv_dq : 4'hz;
   assign DQ[63:4] = 60'hzzzz_zzzz_zzzz_zzzz;
   assign DQS[0]  = drv_dqs_oe ? drv_dqs : 1'bz;
   assign DQS[8:1] = 8'hzz;

   fbdimm_DIMMx4 dut (
      .CK(CK), .bCK(bCK), .CKE(CKE), .bCS(bCS),
      .bRAS(bRAS), .bCAS(bCAS), .bWE(bWE),
      .BA(BA), .Addr(Addr), .DQ(DQ), .CB(CB),
      .DQS(DQS), .bDQS(bDQS), .DM_RDQS(DM_RDQS), .bRDQS(bRDQS),
      .ODT(ODT), .term(term), .CS_SEL(CS_SEL), .l0state(l0state)
   );

   // 200 MHz = 5000 ps period
   always #2500 CK = ~CK;
   always #2500 bCK = ~bCK;

   integer errors;

   // command on rank 0 only: active-low bCS[0]=0, all other ranks deselected
   task cmd(input [2:0] c, input [2:0] b, input [16:0] a);
      begin
         @(negedge CK);
         bCS  = 18'h3fffe;            // rank 0 selected (bit0=0)
         bRAS = {18{c[2]}}; bRAS[0] = c[2];
         bCAS = {18{c[1]}}; bCAS[0] = c[1];
         bWE  = {18{c[0]}}; bWE[0]  = c[0];
         BA = b; Addr = a;
      end
   endtask
   task nop; begin
      @(negedge CK);
      bCS = 18'h3ffff; {bRAS, bCAS, bWE} = {54{1'b1}};
   end endtask

   task wr1(input [2:0] b, input [16:0] a, input [3:0] d0);
      begin
         cmd(3'b100, b, a);            // WRITE
         drv_oe = 1; drv_dqs_oe = 1;
         drv_dq = d0; drv_dqs = 1'b0;
         nop;
         @(negedge CK); drv_dqs = 1'b1;
         @(posedge CK);
         @(negedge CK); drv_dqs = 1'b0;
         @(posedge CK);
         repeat (6) @(negedge CK);
         drv_oe = 0; drv_dqs_oe = 0;
      end
   endtask

   task rd1(input [2:0] b, input [16:0] a, input [3:0] expect, input [127:0] tag);
      begin
         cmd(3'b101, b, a);            // READ
         nop;
         wait (DQ[3:0] !== 4'hz);
         if (DQ[3:0] === expect)
           $display("PASS READ %0s %x", tag, DQ[3:0]);
         else begin
           $display("FAIL READ %0s %x (exp %x)", tag, DQ[3:0], expect);
           errors = errors + 1;
         end
         repeat (4) @(negedge CK);
      end
   endtask

   initial begin
      errors = 0;
      CK = 0; bCK = 1;
      CKE = 18'h3ffff;
      bCS = 18'h3ffff; {bRAS, bCAS, bWE} = {54{1'b1}};
      BA = 0; Addr = 0; ODT = 0; CS_SEL = 8'h01; l0state = 1;
      drv_oe = 0; drv_dq = 0; drv_dqs_oe = 0; drv_dqs = 0;
      repeat (4) @(negedge CK);

      // Setup ba=0: BurstLen = 2, CasLat = 3 ; ba=1: AlignLat = 0
      cmd(3'b000, 3'b000, {10'h0,3'b011,1'b0,3'b001}); nop;
      cmd(3'b000, 3'b001, 17'h0); nop;
      repeat (4) @(negedge CK);
      if (dut.U00.core.BurstLen == 2 && dut.U00.core.CasLat == 3)
        $display("PASS MRS rank0: BurstLen=%0d CasLat=%0d",
                 dut.U00.core.BurstLen, dut.U00.core.CasLat);
      else begin
        $display("FAIL MRS rank0: BurstLen=%0d CasLat=%0d",
                 dut.U00.core.BurstLen, dut.U00.core.CasLat);
        errors = errors + 1;
      end

      // rank1 must NOT have been programmed (bCS[1] stayed high)
      if (dut.U02.core.BurstLen !== 4'd2)
        $display("PASS rank isolation: U02 BurstLen=%0d (unprogrammed)",
                 dut.U02.core.BurstLen);
      else begin
        $display("FAIL rank isolation: U02 was programmed too");
        errors = errors + 1;
      end

      // ACT bank0 row 0x0123, write/read two columns on rank 0
      cmd(3'b011, 3'b000, 17'h0123); nop;
      wr1(3'b000, 17'h0004, 4'hD);
      wr1(3'b000, 17'h0008, 4'h5);
      if (dut.U00.core.mem_free >= 2)
        $display("PASS WRITE rank0: mem_free=%0d", dut.U00.core.mem_free);
      else begin
        $display("FAIL WRITE rank0: mem_free=%0d", dut.U00.core.mem_free);
        errors = errors + 1;
      end

      rd1(3'b000, 17'h0004, 4'hD, "col4");
      rd1(3'b000, 17'h0008, 4'h5, "col8");

      repeat (4) @(negedge CK);
      if (errors == 0) $display("FBDIMM_SMOKE_PASS");
      else             $display("FBDIMM_SMOKE_FAIL %0d", errors);
      $finish;
   end

   initial begin
      #1000000;
      $display("TIMEOUT");
      $finish;
   end

endmodule
