# ============================================================================
# replacement.asm - Shared FIFO / LRU Victim Selection Module
# ============================================================================
# Used by both the Cache module (set-associative & fully associative) and the
# TLB module. Requires `valid` word at offset 0 of every table entry.
# ============================================================================

.text
# ----------------------------------------------------------------------------
# select_victim_generic(a0 = base_addr, a1 = stride_bytes,
#                       a2 = count, a3 = seq_offset)
# Returns:
#   a0 = selected slot index (0 .. count-1)
#   a1 = evicted (0 if an invalid slot was chosen, 1 if a valid line evicted)
# ----------------------------------------------------------------------------
select_victim_generic:
    blez a2, _svg_fallback
    # Pass 1: prefer the first invalid (empty) entry
    mv t0, a0                # ptr = base_addr
    li t1, 0                 # idx = 0
_svg_empty_loop:
    bge t1, a2, _svg_scan_victim
    lw t2, 0(t0)             # valid bit at offset 0
    beqz t2, _svg_found_empty
    add t0, t0, a1
    addi t1, t1, 1
    j _svg_empty_loop

_svg_found_empty:
    mv a0, t1
    li a1, 0
    ret

_svg_scan_victim:
    # Pass 2: all entries valid -> pick minimum sequence value at seq_offset
    li t3, 0                 # best_idx = 0
    add t4, a0, a3
    lw t4, 0(t4)             # best_seq = entry[0].seq

    add t0, a0, a1           # ptr = entry[1]
    li t1, 1                 # idx = 1
_svg_min_loop:
    bge t1, a2, _svg_found_victim
    add t5, t0, a3
    lw t5, 0(t5)             # cur_seq
    bge t5, t4, _svg_next
    mv t4, t5
    mv t3, t1
_svg_next:
    add t0, t0, a1
    addi t1, t1, 1
    j _svg_min_loop

_svg_found_victim:
    mv a0, t3
    li a1, 1
    ret

_svg_fallback:
    li a0, 0
    li a1, 0
    ret
