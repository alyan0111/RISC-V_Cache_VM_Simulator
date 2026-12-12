# ============================================================================
# cache.asm - Unified Parameterized Cache Simulator (Pure RV32I)
# ============================================================================
# Supports Direct-Mapped (org=0), 2-Way Set-Associative (org=1), and
# Fully Associative (org=2) with FIFO (0) or LRU (1) replacement.
#
# Cache Line Layout (24 bytes = 6 words, max 16 lines = 384 bytes):
#   +0:  valid (0/1)
#   +4:  tag
#   +8:  block_id (paddr >> 4)
#   +12: dirty (0/1, set on write)
#   +16: inserted_seq (FIFO timestamp)
#   +20: last_used_seq (LRU timestamp)
# ============================================================================

.data
.align 2
CACHE_MAX_LINES:   .word 16
CACHE_LINE_BYTES:  .word 24
cache_lines:       .space 384   # 16 * 24 bytes

cache_num_ways:    .word 1
cache_num_sets:    .word 8
cache_index_bits:  .word 3
cache_index_mask:  .word 7

.text
# ----------------------------------------------------------------------------
# _mul24(a0 = count) -> a0 = count * 24 (pure RV32I shift-add)
# ----------------------------------------------------------------------------
_mul24:
    slli t0, a0, 4           # count * 16
    slli t1, a0, 3           # count * 8
    add a0, t0, t1
    ret

# ----------------------------------------------------------------------------
# _mulu(a0 = a, a1 = b) -> a0 = a * b (pure RV32I shift-add)
# ----------------------------------------------------------------------------
_mulu:
    li t0, 0
_mu_loop:
    beqz a1, _mu_done
    andi t1, a1, 1
    beqz t1, _mu_skip
    add t0, t0, a0
_mu_skip:
    slli a0, a0, 1
    srli a1, a1, 1
    j _mu_loop
_mu_done:
    mv a0, t0
    ret

# ----------------------------------------------------------------------------
# cache_init() - Configures geometry from cfg_cache_org & cfg_cache_lines
# ----------------------------------------------------------------------------
cache_init:
    lw t0, cfg_cache_lines   # N (4, 8, or 16)
    lw t1, cfg_cache_org     # 0=DM, 1=2-Way, 2=FA

    beqz t1, _ci_dm
    li t2, 1
    beq t1, t2, _ci_2way
_ci_fa:
    mv t3, t0                # ways = N
    li t4, 1                 # sets = 1
    j _ci_geom_done
_ci_dm:
    li t3, 1                 # ways = 1
    mv t4, t0                # sets = N
    j _ci_geom_done
_ci_2way:
    li t3, 2                 # ways = 2
    srli t4, t0, 1           # sets = N / 2

_ci_geom_done:
    la t5, cache_num_ways
    sw t3, 0(t5)
    la t5, cache_num_sets
    sw t4, 0(t5)

    addi t5, t4, -1          # index_mask = sets - 1
    la t6, cache_index_mask
    sw t5, 0(t6)

    # index_bits = log2(sets)
    li t5, 0
    mv t6, t4
_ci_log2:
    li t2, 1
    ble t6, t2, _ci_log2_done
    srli t6, t6, 1
    addi t5, t5, 1
    j _ci_log2
_ci_log2_done:
    la t6, cache_index_bits
    sw t5, 0(t6)

    # Clear all 16 lines
    la t0, cache_lines
    lw t1, CACHE_MAX_LINES
    li t2, 0
_ci_clr:
    bge t2, t1, _ci_done
    sw zero, 0(t0)
    sw zero, 4(t0)
    sw zero, 8(t0)
    sw zero, 12(t0)
    sw zero, 16(t0)
    sw zero, 20(t0)
    addi t0, t0, 24
    addi t2, t2, 1
    j _ci_clr
_ci_done:
    ret

# ----------------------------------------------------------------------------
# cache_access(a0 = paddr, a1 = op, a2 = seq)
# Returns:
#   a0 = hit (1 = HIT, 0 = MISS)
#   a1 = set_idx
#   a2 = way_idx
#   a3 = tag
#   a4 = eviction (1 if a valid line was evicted on miss, else 0)
# ----------------------------------------------------------------------------
cache_access:
    addi sp, sp, -32
    sw ra, 28(sp)
    sw s0, 24(sp)
    sw s1, 20(sp)
    sw s2, 16(sp)
    sw s3, 12(sp)
    sw s4, 8(sp)
    sw s5, 4(sp)
    sw s6, 0(sp)

    mv s0, a1                # s0 = op (0=R, 1=W)
    mv s1, a2                # s1 = seq

    # Address breakdown (16B block -> 4 offset bits)
    srli s2, a0, 4           # s2 = block_num
    lw t0, cache_index_mask
    and s3, s2, t0           # s3 = set_idx
    lw t1, cache_index_bits
    srl s4, s2, t1           # s4 = tag

    # Compute set_base = cache_lines + (set_idx * ways) * 24
    mv a0, s3
    lw a1, cache_num_ways
    jal _mulu                # a0 = set_idx * ways
    jal _mul24               # a0 = byte offset of set
    la t0, cache_lines
    add s5, t0, a0           # s5 = set_base

    # Search all ways in set
    lw s6, cache_num_ways
    mv t0, s5                # line_ptr
    li t1, 0                 # way = 0
_ca_search:
    bge t1, s6, _ca_miss
    lw t2, 0(t0)             # valid
    beqz t2, _ca_next_way
    lw t3, 4(t0)             # tag
    bne t3, s4, _ca_next_way

    # Cache HIT!
    sw s1, 20(t0)            # last_used_seq = seq
    beqz s0, _ca_hit_ret
    li t4, 1
    sw t4, 12(t0)            # dirty = 1 on write
_ca_hit_ret:
    li a0, 1                 # hit = 1
    mv a1, s3                # set_idx
    mv a2, t1                # way
    mv a3, s4                # tag
    li a4, 0                 # eviction = 0
    j _ca_exit

_ca_next_way:
    addi t0, t0, 24
    addi t1, t1, 1
    j _ca_search

_ca_miss:
    # Select replacement slot (invalid preferred, else FIFO=16 / LRU=20)
    mv a0, s5                # set_base
    li a1, 24                # stride
    mv a2, s6                # count = ways
    lw t0, cfg_repl_policy
    li a3, 16                # FIFO offset
    beqz t0, _ca_call_repl
    li a3, 20                # LRU offset
_ca_call_repl:
    jal select_victim_generic
    mv t1, a0                # chosen way
    mv t2, a1                # evicted (0/1)

    # Compute line_ptr = set_base + way * 24
    addi sp, sp, -8
    sw t1, 4(sp)
    sw t2, 0(sp)
    mv a0, t1
    jal _mul24
    add t0, s5, a0           # line_ptr
    lw t2, 0(sp)
    lw t1, 4(sp)
    addi sp, sp, 8

    # Fill cache line
    li t3, 1
    sw t3, 0(t0)             # valid = 1
    sw s4, 4(t0)             # tag
    sw s2, 8(t0)             # block_id = block_num
    sw s0, 12(t0)            # dirty = op (1 on write, 0 on read)
    sw s1, 16(t0)            # inserted_seq = seq
    sw s1, 20(t0)            # last_used_seq = seq

    li a0, 0                 # hit = 0
    mv a1, s3                # set_idx
    mv a2, t1                # way
    mv a3, s4                # tag
    mv a4, t2                # eviction (0/1)

_ca_exit:
    lw s6, 0(sp)
    lw s5, 4(sp)
    lw s4, 8(sp)
    lw s3, 12(sp)
    lw s2, 16(sp)
    lw s1, 20(sp)
    lw s0, 24(sp)
    lw ra, 28(sp)
    addi sp, sp, 32
    ret
