# t2_ddr2 — OpenSPARC T2 DDR2 / FBDIMM behavioral models (GPL-2.0)

Extracted from the OpenSPARC T2 release (`/shared/t2`) for use as a
reference behavioral DRAM model in DDR PHY controller verification.
Everything in this repository is **GPL-2.0** (Sun Microsystems original
headers; see `LICENSE`). Consume it as a git submodule only — do not copy
any part of it into Apache-2.0 or other non-GPL codebases.

## Contents

| File | Origin | Notes |
|---|---|---|
| `model_verilog/mem/dram/dimm.v` | `t2/verif/model/verilog/mem/dram/dimm.v` (368 lines) | Original DDR2 rank model, unmodified. Uses the Sun/Infineon VCS PLI `$read_mem`/`$write_mem` store — **does not run under iverilog/Verilator**. |
| `model_verilog/mem/dram/fbdimm_DIMMx4.v` | same tree (313 lines) | Original 18-rank FBDIMM DDR2 channel wrapper, unmodified. Instantiates 18× `dimm` (16 DQ nibbles on DQ[63:0] + CB chips on ranks 8/17). |
| `model_verilog/mem/dram/dimm_iverilog.v` | GPL-2.0 derivative | `dimm.v` with the PLI store replaced by an in-RTL CAM (MEMD entries of `{valid,addr,data}`, linear probe). Command decode, dual-edge latency pipeline, mode setup and inout/OE bus handling unchanged. |
| `model_verilog/mem/dram/dimm_shim.v` | GPL-2.0 derivative | Module `dimm` forwarding to `dimm_iverilog`, so `fbdimm_DIMMx4` can elaborate against the CAM model. Compile shim + `dimm_iverilog.v` **instead of** `dimm.v`. |
| `env_cmp/tb_dimm_smoke.v` | GPL-2.0 derivative | Single-rank smoke test: pseudo-MRS setup → ACT → WRITE → READ. **SMOKE_PASS** under iverilog. |
| `env_cmp/tb_fbdimm_smoke.v` | GPL-2.0 derivative | 18-rank wrapper smoke test on rank 0: setup/ACT/WRITE/READ + rank-isolation check. **FBDIMM_SMOKE_PASS** under iverilog. |

## Model behavior contract (measured, not just read)

- `cs` is **active-low** (`cs_d[0]==0` selects the chip); command decode is
  one-hot on `{cs_d[0], ras_d, cas_d, we_d}`: `0101`=Read, `0100`=Write,
  `0011`=ACT, `0000`=Setup. No REF/PRE decode, no real MRS/EMRS — the
  Setup command writes `BurstLen`/`CasLat` (ba=0) and `AlignLat` (ba=1).
- Host must drive `dqs` during writes: the model samples `dataq_d` on both
  dqs edges and `Write_mem` consumes it when the write queue drains.
- Latency pipeline: 32-deep dual-edge shift queues;
  `ReadLat = AlignLat + CasLat`, `WriteLat = ReadLat - 1`.
- X4 organization: 4 bits per access (compile with `-DX4`; `-DX8` ports
  exist but the PLI-era store was already 4-bit-only upstream).
- Bank count parameterized: default 8 banks (bank_width=3),
  `-DDRAM_BANK_BITS2` for 4.
- `timescale 1ps/1ps`, input registration delay `dly = 400` ps.

## Compile / run

```
# single-rank smoke
iverilog -g2005 -DX4 -o /tmp/tb1 env_cmp/tb_dimm_smoke.v \
    model_verilog/mem/dram/dimm_iverilog.v && vvp /tmp/tb1

# 18-rank FBDIMM wrapper smoke (shim replaces original dimm.v)
iverilog -g2005 -DX4 -o /tmp/tb2 env_cmp/tb_fbdimm_smoke.v \
    model_verilog/mem/dram/fbdimm_DIMMx4.v \
    model_verilog/mem/dram/dimm_shim.v \
    model_verilog/mem/dram/dimm_iverilog.v && vvp /tmp/tb2
```

Expected output ends with `SMOKE_PASS` / `FBDIMM_SMOKE_PASS`.

## Known limitations (inherent to the original Sun model)

- No REF/PRE commands, no ODT/OCD behavior, no real MRS/EMRS decode
  (ODT/CKE inputs on the FBDIMM wrapper are dead-ended upstream).
- `dm_rdqs` mirrors `dqs` (single-bit model, not a true differential pair).
- `ecc`/`CB` storage is not modeled (4-bit data store only).
- The CAM store drops the PLI's `cs_sel` multi-image select: one model
  instance = one independent store. Rank isolation is per-instance, which
  matches how the wrapper uses it.
- The FBDIMM **AMB protocol** models (`t2/verif/model/verilog/mem/fbdimm/`,
  ~970 KB: channel CRC/deskew/training FSMs) are **not** extracted here —
  they model the FBDIMM channel protocol, not the DDR2 DRAM side, and are
  out of scope for direct-attach DDR2 PHY verification.
