# Algorithms & Data Structures

## 1. Address Translation (`virtual_memory.asm`, `tlb.asm`, `page_table.asm`)
1. Extract `VPN = vaddr >> 8` and `page_offset = vaddr & 0xFF`.
2. If `cfg_tlb_enabled == 1`, scan `tlb_table[0 .. cfg_tlb_size - 1]`. On valid VPN match:
   - Increment `stat_tlb_hits`.
   - Under LRU (`cfg_repl_policy == 1`), update `repl_seq = seq`.
   - Return `pfn` immediately (Page Table walk is skipped).
3. On TLB miss (or TLB disabled), increment `stat_pt_walks` and scan `pt_table[0 .. 15]` for `valid == 1 && vpn == VPN`.
4. If unmapped (`pfn == -1`), increment `stat_page_faults` and invoke `pt_handle_fault`:
   - If `pt_next_frame < cfg_num_frames`, allocate `pt_next_frame++`.
   - Otherwise, scan valid page-table entries for minimum `alloc_seq`, invalidate that entry and its TLB entry (`tlb_invalidate_vpn`), and reuse its `pfn`.
5. If TLB is enabled, insert `(VPN, PFN, seq)` into the TLB via `select_victim_generic`.
6. Construct `paddr = (PFN << 8) | page_offset`.

## 2. Unified Cache Lookup (`cache.asm`)
Every cache line occupies 24 bytes: `(valid, tag, block_id, dirty, inserted_seq, last_used_seq)`.
1. Compute `block_num = paddr >> 4`, `set_idx = block_num & cache_index_mask`, `tag = block_num >> cache_index_bits`.
2. Scan `way = 0 .. cache_num_ways - 1` starting at `cache_lines + (set_idx * cache_num_ways) * 24`:
   - If `valid == 1 && line.tag == tag`: **Cache HIT**; update `last_used_seq = seq`, set `dirty = 1` on write.
3. On miss, call `select_victim_generic` over the set's ways:
   - First pass chooses the first `valid == 0` slot (`eviction = 0`).
   - Second pass chooses the minimum `inserted_seq` (FIFO, offset `+16`) or `last_used_seq` (LRU, offset `+20`) (`eviction = 1`).
4. Write the new block metadata into the chosen line.

## 3. Shared Replacement (`replacement.asm`)
`select_victim_generic(base_addr, stride_bytes, count, seq_offset)` implements a single reusable two-pass algorithm used by both `cache.asm` and `tlb.asm`.

## 4. Pure RV32I Fixed-Point Math (`statistics.asm`)
`_mulu` (binary shift-add) and `_divu` (32-step restoring division) compute percentages and AMAT scaled by `100` (`x100`) with zero-denominator guards, avoiding any dependency on the `M` multiply/divide extension.
