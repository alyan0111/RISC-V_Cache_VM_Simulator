# ============================================================================
# config.asm - Simulator Configuration Parameters (RV32I / RARS)
# ============================================================================
# Edit these values directly in RARS (or via the Python RARS Launcher) to test
# different cache organizations, replacement policies, TLB states, and traces.
# ============================================================================

.data
.align 2

# Trace selection:
#   0 = Sequential Access (spatial locality)
#   1 = Repeated Access (temporal locality + reads/writes)
#   2 = Conflict Access (blocks mapping to Set 0 in Direct-Mapped)
#   3 = Replacement Policy Differentiator (FIFO vs LRU on Set 0)
#   4 = Random-like & VM Stress (TLB evictions + page faults)
cfg_trace_id:           .word 0

# Cache organization:
#   0 = Direct-Mapped (ways = 1)
#   1 = 2-Way Set-Associative (ways = 2)
#   2 = Fully Associative (ways = cfg_cache_lines)
cfg_cache_org:          .word 0

# Replacement policy (used for 2-Way, Fully Associative, and TLB):
#   0 = FIFO (First-In, First-Out)
#   1 = LRU  (Least Recently Used)
cfg_repl_policy:        .word 1

# TLB enable flag:
#   0 = Disabled (every access walks page table)
#   1 = Enabled
cfg_tlb_enabled:        .word 1

# Geometry parameters (powers of two; max cache lines = 16, max TLB = 8, max frames = 8):
cfg_cache_lines:        .word 8
cfg_block_size:         .word 16
cfg_page_size:          .word 256
cfg_tlb_size:           .word 4
cfg_num_frames:         .word 8

# Timing assumptions for AMAT estimation (cycles):
cfg_cache_hit_cycles:   .word 1
cfg_cache_miss_penalty: .word 20
cfg_tlb_miss_penalty:   .word 10
cfg_page_fault_penalty: .word 100
