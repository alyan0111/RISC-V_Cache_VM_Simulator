# ============================================================================
# page_table.asm - Simplified Software-Managed Page Table
# ============================================================================
# Supports up to 16 page-table entries.
# Entry layout (16 bytes):
#   +0: valid (0/1)
#   +4: vpn
#   +8: pfn
#  +12: alloc_seq (used for FIFO page-frame replacement if frames exhaust)
# ============================================================================

.data
.align 2
PT_MAX_ENTRIES:  .word 16
PT_ENTRY_BYTES:  .word 16
pt_table:        .space 256   # 16 * 16 bytes
pt_next_frame:   .word 0
pt_alloc_seq:    .word 0

.text
# ----------------------------------------------------------------------------
# pt_init() - Resets page table and pre-maps VPN 0 -> PFN 0 and VPN 1 -> PFN 1
# ----------------------------------------------------------------------------
pt_init:
    la t0, pt_table
    lw t1, PT_MAX_ENTRIES
    li t2, 0
_pti_loop:
    bge t2, t1, _pti_premap
    sw zero, 0(t0)
    sw zero, 4(t0)
    sw zero, 8(t0)
    sw zero, 12(t0)
    addi t0, t0, 16
    addi t2, t2, 1
    j _pti_loop

_pti_premap:
    la t0, pt_table
    li t1, 1
    # Entry 0: VPN 0 -> PFN 0
    sw t1, 0(t0)
    sw zero, 4(t0)
    sw zero, 8(t0)
    sw t1, 12(t0)
    # Entry 1: VPN 1 -> PFN 1
    sw t1, 16(t0)
    sw t1, 20(t0)
    sw t1, 24(t0)
    li t2, 2
    sw t2, 28(t0)

    la t3, pt_next_frame
    sw t2, 0(t3)
    la t3, pt_alloc_seq
    sw t2, 0(t3)
    ret

# ----------------------------------------------------------------------------
# pt_lookup(a0 = vpn) -> a0 = pfn (or -1 if unmapped / page fault)
# ----------------------------------------------------------------------------
pt_lookup:
    la t0, pt_table
    lw t1, PT_MAX_ENTRIES
    li t2, 0
_ptl_loop:
    bge t2, t1, _ptl_miss
    lw t3, 0(t0)
    beqz t3, _ptl_next
    lw t4, 4(t0)
    bne t4, a0, _ptl_next
    lw a0, 8(t0)
    ret
_ptl_next:
    addi t0, t0, 16
    addi t2, t2, 1
    j _ptl_loop
_ptl_miss:
    li a0, -1
    ret

# ----------------------------------------------------------------------------
# pt_handle_fault(a0 = vpn) -> a0 = allocated pfn
# Allocates next free physical frame, or evicts oldest frame via FIFO.
# ----------------------------------------------------------------------------
pt_handle_fault:
    addi sp, sp, -16
    sw ra, 12(sp)
    sw s0, 8(sp)
    sw s1, 4(sp)

    mv s0, a0                # s0 = requested vpn

    # Increment global allocation sequence
    la t0, pt_alloc_seq
    lw s1, 0(t0)
    addi s1, s1, 1
    sw s1, 0(t0)

    # Check if free physical frame is available
    la t0, pt_next_frame
    lw t1, 0(t0)
    lw t2, cfg_num_frames
    bge t1, t2, _pthf_evict_frame

    # Free frame available: pfn = t1
    mv t3, t1
    addi t1, t1, 1
    sw t1, 0(t0)
    j _pthf_insert_entry

_pthf_evict_frame:
    # All physical frames in use: scan VALID entries for smallest alloc_seq
    la t0, pt_table
    lw t1, PT_MAX_ENTRIES
    li t2, 0                 # idx
    li t4, -1                # best_ptr (-1 = none yet)
    li t5, 0                 # best_seq
_pthf_ev_loop:
    bge t2, t1, _pthf_ev_apply
    lw t6, 0(t0)             # valid
    beqz t6, _pthf_ev_next
    lw a1, 12(t0)            # alloc_seq
    bltz t4, _pthf_ev_take
    bge a1, t5, _pthf_ev_next
_pthf_ev_take:
    mv t4, t0
    mv t5, a1
_pthf_ev_next:
    addi t0, t0, 16
    addi t2, t2, 1
    j _pthf_ev_loop

_pthf_ev_apply:
    lw t3, 8(t4)             # reuse its pfn
    lw t6, 4(t4)             # evicted vpn
    sw zero, 0(t4)           # invalidate evicted PT entry

    # Invalidate stale TLB entry for evicted VPN
    addi sp, sp, -8
    sw t3, 4(sp)
    mv a0, t6
    jal tlb_invalidate_vpn
    lw t3, 4(sp)
    addi sp, sp, 8

_pthf_insert_entry:
    # Find an invalid slot in pt_table (guaranteed to exist)
    la t0, pt_table
    lw t1, PT_MAX_ENTRIES
    li t2, 0
_pthf_slot_loop:
    bge t2, t1, _pthf_done
    lw t4, 0(t0)
    beqz t4, _pthf_write
    addi t0, t0, 16
    addi t2, t2, 1
    j _pthf_slot_loop

_pthf_write:
    li t4, 1
    sw t4, 0(t0)             # valid = 1
    sw s0, 4(t0)             # vpn
    sw t3, 8(t0)             # pfn
    sw s1, 12(t0)            # alloc_seq
    mv a0, t3                # return allocated pfn

_pthf_done:
    lw s1, 4(sp)
    lw s0, 8(sp)
    lw ra, 12(sp)
    addi sp, sp, 16
    ret
