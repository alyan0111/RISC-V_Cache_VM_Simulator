# ============================================================================
# virtual_memory.asm - Virtual-to-Physical Address Translation Module
# ============================================================================
# Coordinates TLB lookup, Page Table lookup, and Page Fault handling.
# Page size = 256 bytes -> VPN = vaddr >> 8, Page Offset = vaddr & 0xFF.
#
# TLB result codes:
#   0 = MISS, 1 = HIT, 2 = BYPASS (when cfg_tlb_enabled == 0)
# ============================================================================

.text
# ----------------------------------------------------------------------------
# vm_translate(a0 = vaddr, a1 = seq)
# Returns:
#   a0 = paddr
#   a1 = vpn
#   a2 = page_offset
#   a3 = tlb_result (0=MISS, 1=HIT, 2=BYPASS)
#   a4 = page_fault (0/1)
# ----------------------------------------------------------------------------
vm_translate:
    addi sp, sp, -28
    sw ra, 24(sp)
    sw s0, 20(sp)
    sw s1, 16(sp)
    sw s2, 12(sp)
    sw s3, 8(sp)
    sw s4, 4(sp)
    sw s5, 0(sp)

    mv s0, a1                # s0 = seq
    srli s1, a0, 8           # s1 = vpn
    andi s2, a0, 0xFF        # s2 = page_offset
    li s3, 2                 # s3 = tlb_result (default BYPASS)
    li s4, 0                 # s4 = page_fault (default 0)

    lw t0, cfg_tlb_enabled
    beqz t0, _vm_pt_walk

    # TLB is enabled: count access and search TLB
    la t1, stat_tlb_accesses
    lw t2, 0(t1)
    addi t2, t2, 1
    sw t2, 0(t1)

    mv a0, s1
    mv a1, s0
    jal tlb_lookup
    bltz a0, _vm_tlb_miss

    # TLB HIT
    mv s5, a0                # s5 = pfn
    li s3, 1                 # tlb_result = HIT
    la t1, stat_tlb_hits
    lw t2, 0(t1)
    addi t2, t2, 1
    sw t2, 0(t1)
    j _vm_build_pa

_vm_tlb_miss:
    li s3, 0                 # tlb_result = MISS
    la t1, stat_tlb_misses
    lw t2, 0(t1)
    addi t2, t2, 1
    sw t2, 0(t1)

_vm_pt_walk:
    # Count page-table walk (occurs on TLB miss or TLB disabled)
    la t1, stat_pt_walks
    lw t2, 0(t1)
    addi t2, t2, 1
    sw t2, 0(t1)

    mv a0, s1
    jal pt_lookup
    bgez a0, _vm_pt_hit

    # Page Fault!
    li s4, 1
    la t1, stat_page_faults
    lw t2, 0(t1)
    addi t2, t2, 1
    sw t2, 0(t1)

    mv a0, s1
    jal pt_handle_fault      # returns allocated pfn in a0

_vm_pt_hit:
    mv s5, a0                # s5 = pfn

    # Update TLB if enabled
    lw t0, cfg_tlb_enabled
    beqz t0, _vm_build_pa
    mv a0, s1
    mv a1, s5
    mv a2, s0
    jal tlb_insert

_vm_build_pa:
    slli t0, s5, 8
    or a0, t0, s2            # paddr = (pfn << 8) | page_offset
    mv a1, s1                # vpn
    mv a2, s2                # page_offset
    mv a3, s3                # tlb_result
    mv a4, s4                # page_fault

    lw s5, 0(sp)
    lw s4, 4(sp)
    lw s3, 8(sp)
    lw s2, 12(sp)
    lw s1, 16(sp)
    lw s0, 20(sp)
    lw ra, 24(sp)
    addi sp, sp, 28
    ret
