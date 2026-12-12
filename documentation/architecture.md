# System Architecture & Design Decisions

## 1. End-to-End Request Flow
For each trace request `(operation, virtual_address, write_data)` in `assembly/main.asm`:

```text
Memory Trace (trace_input.asm)
        |
        v
Virtual Memory & TLB (virtual_memory.asm)
  - Split VA (32-bit): VPN = VA >> 8, PageOffset = VA & 0xFF
  - If TLB enabled: search TLB (tlb.asm)
      -> HIT: obtain PFN directly
      -> MISS: walk Page Table (page_table.asm)
  - If TLB disabled: walk Page Table directly
  - On PT miss: record page_fault, allocate free frame (or FIFO evict frame + invalidate TLB)
  - Build Physical Address: PA = (PFN << 8) | PageOffset
        |
        v
Cache Subsystem (cache.asm + replacement.asm)
  - Block number = PA >> 4 (16B blocks -> 4 offset bits)
  - Set index = block_num & (num_sets - 1)
  - Tag = block_num >> log2(num_sets)
  - Search all ways in set; on miss, pick invalid slot or FIFO/LRU victim
        |
        v
Main Memory Model (main_memory.asm)
  - Bounds-checked word read/write in 2048-byte simulated array
        |
        v
Statistics & CSV Export (statistics.asm + output.asm)
  - Fixed-point (x100) metrics & AMAT -> summary.csv, events.csv, tables.csv
        |
        v
Python Visualizer (visualizer/app.py)
  - Reads exported CSVs only; renders dashboard, pipeline, tables, and charts
```

## 2. Finalized Design Parameters

| Decision | Implementation |
|---|---|
| ISA Subset | Pure RISC-V **RV32I** (shift-add multiply & restoring division) |
| Address Width | 32 bits, byte-addressed |
| Page Size | 256 bytes (`page_offset_bits = 8`) |
| Physical Memory | 8 frames x 256 B = 2048 bytes (512 words), pre-maps VPN 0->PFN 0, VPN 1->PFN 1 |
| Page Table | Software-managed array (16 entries x 16 B: `valid, vpn, pfn, alloc_seq`) |
| TLB | Up to 8 entries (default 4 x 16 B: `valid, vpn, pfn, repl_seq`), bypassable |
| Cache Block Size | 16 bytes (`block_offset_bits = 4`) |
| Cache Capacity | Configurable 4, 8, or 16 lines (default 8 lines = 128 B) |
| Organizations | Direct-Mapped (`ways=1`), 2-Way (`ways=2`), Fully Associative (`ways=N`) |
| Replacement | FIFO (`inserted_seq`) and LRU (`last_used_seq`), invalid slots filled first |
| Output Format | `summary.csv`, `events.csv`, `tables.csv` via RARS syscalls `1024/64/57` |

## 3. AMAT Equations (Zero Double-Counting)
- **Cache AMAT:**
  `Cache_AMAT = Hit_Time + (Cache_Misses / Cache_Accesses) * Cache_Miss_Penalty`
- **Extended System AMAT:**
  `System_AMAT = Cache_AMAT + (PT_Walks / Total_Requests) * TLB_Miss_Penalty + (Page_Faults / Total_Requests) * Page_Fault_Penalty`
  *(When TLB is enabled, `PT_Walks == TLB_Misses`; when TLB is disabled, `PT_Walks == Total_Requests`.)*
