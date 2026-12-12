# ============================================================================
# statistics.asm - Performance Counters & Fixed-Point Metrics (Pure RV32I)
# ============================================================================
# Rates and AMAT are scaled by 100 (fixed-point 2 decimal places) using
# integer arithmetic without RV32M instructions and with zero-division guards.
# ============================================================================

.data
.align 2
stat_total_requests:     .word 0
stat_reads:              .word 0
stat_writes:             .word 0
stat_tlb_accesses:       .word 0
stat_tlb_hits:           .word 0
stat_tlb_misses:         .word 0
stat_pt_walks:           .word 0
stat_page_faults:        .word 0
stat_cache_accesses:     .word 0
stat_cache_hits:         .word 0
stat_cache_misses:       .word 0
stat_evictions:          .word 0

# Derived metrics (scaled by 100, e.g. 7250 = 72.50%, 380 = 3.80 cycles)
stat_cache_hit_rate_x100:  .word 0
stat_cache_miss_rate_x100: .word 0
stat_tlb_hit_rate_x100:    .word 0
stat_tlb_miss_rate_x100:   .word 0
stat_pf_rate_x100:         .word 0
stat_cache_amat_x100:      .word 0
stat_system_amat_x100:     .word 0

.text
# ----------------------------------------------------------------------------
# _divu(a0 = dividend, a1 = divisor) -> a0 = quotient, a1 = remainder
# Pure RV32I restoring unsigned division; returns 0,0 if divisor == 0.
# ----------------------------------------------------------------------------
_divu:
    beqz a1, _divu_zero
    li t0, 0                 # quotient
    li t1, 0                 # remainder
    li t2, 32                # bit counter
_divu_loop:
    slli t1, t1, 1
    srli t3, a0, 31
    or t1, t1, t3
    slli a0, a0, 1
    slli t0, t0, 1
    bltu t1, a1, _divu_next
    sub t1, t1, a1
    ori t0, t0, 1
_divu_next:
    addi t2, t2, -1
    bgtz t2, _divu_loop
    mv a0, t0
    mv a1, t1
    ret
_divu_zero:
    li a0, 0
    li a1, 0
    ret

# ----------------------------------------------------------------------------
# _pct_x100(a0 = num, a1 = den) -> a0 = round((num * 10000) / den)
# Example: 72 / 100 -> 7200 (represents 72.00%)
# ----------------------------------------------------------------------------
_pct_x100:
    beqz a1, _pct_zero
    addi sp, sp, -12
    sw ra, 8(sp)
    sw a1, 4(sp)
    li a1, 10000
    jal _mulu
    lw a1, 4(sp)
    # Round half-up: (num*10000 + den/2) / den
    srli t0, a1, 1
    add a0, a0, t0
    jal _divu
    lw ra, 8(sp)
    addi sp, sp, 12
    ret
_pct_zero:
    li a0, 0
    ret

# ----------------------------------------------------------------------------
# stats_init() - Zeroes all counters and derived metrics
# ----------------------------------------------------------------------------
stats_init:
    la t0, stat_total_requests
    li t1, 19
_si_loop:
    beqz t1, _si_done
    sw zero, 0(t0)
    addi t0, t0, 4
    addi t1, t1, -1
    j _si_loop
_si_done:
    ret

# ----------------------------------------------------------------------------
# stats_compute() - Calculates rates and AMAT (x100) from simulation counters
# ----------------------------------------------------------------------------
stats_compute:
    addi sp, sp, -16
    sw ra, 12(sp)
    sw s0, 8(sp)
    sw s1, 4(sp)
    sw s2, 0(sp)

    # Cache hit & miss rates (denominator = stat_cache_accesses)
    lw a0, stat_cache_hits
    lw a1, stat_cache_accesses
    jal _pct_x100
    la t0, stat_cache_hit_rate_x100
    sw a0, 0(t0)

    lw a0, stat_cache_misses
    lw a1, stat_cache_accesses
    jal _pct_x100
    la t0, stat_cache_miss_rate_x100
    sw a0, 0(t0)

    # TLB hit & miss rates (denominator = stat_tlb_accesses)
    lw a0, stat_tlb_hits
    lw a1, stat_tlb_accesses
    jal _pct_x100
    la t0, stat_tlb_hit_rate_x100
    sw a0, 0(t0)

    lw a0, stat_tlb_misses
    lw a1, stat_tlb_accesses
    jal _pct_x100
    la t0, stat_tlb_miss_rate_x100
    sw a0, 0(t0)

    # Page-fault rate (denominator = stat_total_requests)
    lw a0, stat_page_faults
    lw a1, stat_total_requests
    jal _pct_x100
    la t0, stat_pf_rate_x100
    sw a0, 0(t0)

    # Cache AMAT (x100) = Hit_Time*100 + (Cache_Misses * Miss_Penalty * 100) / Cache_Accesses
    lw t0, cfg_cache_hit_cycles
    li a0, 100
    mv a1, t0
    jal _mulu
    mv s0, a0                # s0 = Hit_Time * 100

    lw t0, stat_cache_accesses
    beqz t0, _sc_zero_amat
    lw a0, stat_cache_misses
    lw a1, cfg_cache_miss_penalty
    jal _mulu
    li a1, 100
    jal _mulu
    lw a1, stat_cache_accesses
    srli t1, a1, 1
    add a0, a0, t1
    jal _divu
    add s1, s0, a0           # s1 = cache_amat_x100
    la t0, stat_cache_amat_x100
    sw s1, 0(t0)

    # System AMAT (x100) = Cache_AMAT + (PT_Walks * TLB_Miss_Penalty * 100) / Total_Req
    #                                 + (Page_Faults * PF_Penalty * 100) / Total_Req
    lw s2, stat_total_requests
    beqz s2, _sc_sys_done

    lw a0, stat_pt_walks
    lw a1, cfg_tlb_miss_penalty
    jal _mulu
    li a1, 100
    jal _mulu
    mv a1, s2
    srli t1, a1, 1
    add a0, a0, t1
    jal _divu
    add s1, s1, a0

    lw a0, stat_page_faults
    lw a1, cfg_page_fault_penalty
    jal _mulu
    li a1, 100
    jal _mulu
    mv a1, s2
    srli t1, a1, 1
    add a0, a0, t1
    jal _divu
    add s1, s1, a0

_sc_sys_done:
    la t0, stat_system_amat_x100
    sw s1, 0(t0)
    j _sc_exit

_sc_zero_amat:
    la t0, stat_cache_amat_x100
    sw zero, 0(t0)
    la t0, stat_system_amat_x100
    sw zero, 0(t0)

_sc_exit:
    lw s2, 0(sp)
    lw s1, 4(sp)
    lw s0, 8(sp)
    lw ra, 12(sp)
    addi sp, sp, 16
    ret
