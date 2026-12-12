# ============================================================================
# tlb.asm - Translation Lookaside Buffer (TLB) Module
# ============================================================================
# Supports up to 8 TLB entries.
# Entry layout (16 bytes):
#   +0: valid (0/1)
#   +4: vpn
#   +8: pfn
#  +12: repl_seq (insertion seq for FIFO, last-used seq for LRU)
# ============================================================================

.data
.align 2
TLB_MAX_ENTRIES: .word 8
TLB_ENTRY_BYTES: .word 16
tlb_table:       .space 128   # 8 * 16 bytes

.text
# ----------------------------------------------------------------------------
# tlb_init() - Clears all TLB entries
# ----------------------------------------------------------------------------
tlb_init:
    la t0, tlb_table
    lw t1, TLB_MAX_ENTRIES
    li t2, 0
_ti_loop:
    bge t2, t1, _ti_done
    sw zero, 0(t0)
    sw zero, 4(t0)
    sw zero, 8(t0)
    sw zero, 12(t0)
    addi t0, t0, 16
    addi t2, t2, 1
    j _ti_loop
_ti_done:
    ret

# ----------------------------------------------------------------------------
# tlb_lookup(a0 = vpn, a1 = seq) -> a0 = pfn (or -1 on miss)
# Updates repl_seq on hit when cfg_repl_policy == 1 (LRU).
# ----------------------------------------------------------------------------
tlb_lookup:
    la t0, tlb_table
    lw t1, cfg_tlb_size
    li t2, 0
_tl_loop:
    bge t2, t1, _tl_miss
    lw t3, 0(t0)             # valid
    beqz t3, _tl_next
    lw t4, 4(t0)             # vpn
    bne t4, a0, _tl_next
    # TLB Hit
    lw t5, cfg_repl_policy
    beqz t5, _tl_ret_pfn     # FIFO does not refresh on hit
    sw a1, 12(t0)            # LRU updates last-used sequence
_tl_ret_pfn:
    lw a0, 8(t0)             # pfn
    ret
_tl_next:
    addi t0, t0, 16
    addi t2, t2, 1
    j _tl_loop
_tl_miss:
    li a0, -1
    ret

# ----------------------------------------------------------------------------
# tlb_insert(a0 = vpn, a1 = pfn, a2 = seq)
# Inserts or replaces an entry using replacement.asm.
# ----------------------------------------------------------------------------
tlb_insert:
    addi sp, sp, -16
    sw ra, 12(sp)
    sw s0, 8(sp)
    sw s1, 4(sp)
    sw s2, 0(sp)

    mv s0, a0                # vpn
    mv s1, a1                # pfn
    mv s2, a2                # seq

    # Check if vpn already present (update in place if so)
    la t0, tlb_table
    lw t1, cfg_tlb_size
    li t2, 0
_tins_dup_loop:
    bge t2, t1, _tins_choose
    lw t3, 0(t0)
    beqz t3, _tins_dup_next
    lw t4, 4(t0)
    beq t4, s0, _tins_write_ptr
_tins_dup_next:
    addi t0, t0, 16
    addi t2, t2, 1
    j _tins_dup_loop

_tins_choose:
    la a0, tlb_table
    li a1, 16
    lw a2, cfg_tlb_size
    li a3, 12                # repl_seq offset
    jal select_victim_generic
    slli t0, a0, 4
    la t1, tlb_table
    add t0, t1, t0

_tins_write_ptr:
    li t1, 1
    sw t1, 0(t0)             # valid = 1
    sw s0, 4(t0)             # vpn
    sw s1, 8(t0)             # pfn
    sw s2, 12(t0)            # repl_seq

    lw s2, 0(sp)
    lw s1, 4(sp)
    lw s0, 8(sp)
    lw ra, 12(sp)
    addi sp, sp, 16
    ret

# ----------------------------------------------------------------------------
# tlb_invalidate_vpn(a0 = vpn) - Invalidates TLB entry when a frame is evicted
# ----------------------------------------------------------------------------
tlb_invalidate_vpn:
    la t0, tlb_table
    lw t1, cfg_tlb_size
    li t2, 0
_tinv_loop:
    bge t2, t1, _tinv_done
    lw t3, 0(t0)
    beqz t3, _tinv_next
    lw t4, 4(t0)
    bne t4, a0, _tinv_next
    sw zero, 0(t0)
_tinv_next:
    addi t0, t0, 16
    addi t2, t2, 1
    j _tinv_loop
_tinv_done:
    ret
