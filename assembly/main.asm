# ============================================================================
# main.asm - RISC-V RV32I Cache & Virtual Memory Simulator Entry Point
# ============================================================================
# Open this file in RARS and click Assemble & Run (do NOT enable
# "Assemble all files in directory", because .include pulls in all modules).
# ============================================================================

.text
    j main                   # Ensures entry reaches main even if RARS "Initialize PC to global 'main'" is off

.include "config.asm"
.include "trace_input.asm"
.include "main_memory.asm"
.include "replacement.asm"
.include "tlb.asm"
.include "page_table.asm"
.include "cache.asm"
.include "virtual_memory.asm"
.include "statistics.asm"
.include "output.asm"

.text
.globl main

main:
    # 1. Initialize all hardware models & counters
    jal mem_init
    jal pt_init
    jal tlb_init
    jal cache_init
    jal stats_init
    jal trace_select
    jal output_events_init

    # 2. Loop through every request in the active memory-access trace
    li s0, 0                 # s0 = index (0 .. active_trace_count - 1)
    lw s1, active_trace_count

sim_loop:
    bge s0, s1, sim_finish
    addi s2, s0, 1           # s2 = 1-based request sequence number

    # Fetch request: a0=op, a1=vaddr, a2=wdata
    mv a0, s0
    jal trace_get
    mv s3, a0                # s3 = op (0=R, 1=W)
    mv s4, a1                # s4 = vaddr
    mv s5, a2                # s5 = wdata

    # Update request & read/write counters
    la t0, stat_total_requests
    lw t1, 0(t0)
    addi t1, t1, 1
    sw t1, 0(t0)

    bnez s3, _is_write
    la t0, stat_reads
    j _inc_rw
_is_write:
    la t0, stat_writes
_inc_rw:
    lw t1, 0(t0)
    addi t1, t1, 1
    sw t1, 0(t0)

    # Record request basics
    la t0, cur_ev_req
    sw s2, 0(t0)
    la t0, cur_ev_op
    sw s3, 0(t0)
    la t0, cur_ev_va
    sw s4, 0(t0)
    la t0, cur_ev_wdata
    sw s5, 0(t0)

    # Step A: Virtual Memory & TLB Translation
    mv a0, s4
    mv a1, s2
    jal vm_translate         # a0=pa, a1=vpn, a2=poff, a3=tlb_res, a4=pf
    mv s6, a0                # s6 = paddr

    la t0, cur_ev_pa
    sw s6, 0(t0)
    la t0, cur_ev_vpn
    sw a1, 0(t0)
    la t0, cur_ev_poff
    sw a2, 0(t0)
    la t0, cur_ev_tlb
    sw a3, 0(t0)
    la t0, cur_ev_pf
    sw a4, 0(t0)

    # Step B: Cache Lookup & Update
    la t0, stat_cache_accesses
    lw t1, 0(t0)
    addi t1, t1, 1
    sw t1, 0(t0)

    mv a0, s6
    mv a1, s3
    mv a2, s2
    jal cache_access         # a0=hit, a1=set, a2=way, a3=tag, a4=evict

    la t0, cur_ev_chit
    sw a0, 0(t0)
    la t0, cur_ev_cset
    sw a1, 0(t0)
    la t0, cur_ev_cway
    sw a2, 0(t0)
    la t0, cur_ev_ctag
    sw a3, 0(t0)
    la t0, cur_ev_evict
    sw a4, 0(t0)

    beqz a0, _cache_was_miss
    la t0, stat_cache_hits
    j _upd_cache_stat
_cache_was_miss:
    la t0, stat_cache_misses
_upd_cache_stat:
    lw t1, 0(t0)
    addi t1, t1, 1
    sw t1, 0(t0)

    beqz a4, _after_evict
    la t0, stat_evictions
    lw t1, 0(t0)
    addi t1, t1, 1
    sw t1, 0(t0)
_after_evict:

    # Step C: Main Memory Read / Write Service
    bnez s3, _mem_do_write
    mv a0, s6
    jal mem_read
    j _after_mem
_mem_do_write:
    mv a0, s6
    mv a1, s5
    jal mem_write
_after_mem:

    # Step D: Log event row
    jal output_append_event

    addi s0, s0, 1
    j sim_loop

sim_finish:
    # 3. Compute derived rates & AMAT, then export all CSVs + print console summary
    jal stats_compute
    jal output_write_all

    li a7, 10
    ecall
