# ============================================================================
# main_memory.asm - Simplified Physical Main Memory Model
# ============================================================================
# Models 8 physical frames * 256 bytes/frame = 2048 bytes (512 words).
# Provides bounds-checked word read and write routines.
# ============================================================================

.data
.align 2
MEM_SIZE_BYTES: .word 2048
MEM_NUM_WORDS:  .word 512
main_mem_words: .space 2048
mem_oob_count:  .word 0

.text
# ----------------------------------------------------------------------------
# mem_init() - Initializes simulated memory words to recognizable pattern
# ----------------------------------------------------------------------------
mem_init:
    la t0, main_mem_words
    lw t1, MEM_NUM_WORDS
    li t2, 0
    li t3, 0xA000
_mi_loop:
    bge t2, t1, _mi_done
    add t4, t3, t2
    sw t4, 0(t0)
    addi t0, t0, 4
    addi t2, t2, 1
    j _mi_loop
_mi_done:
    la t0, mem_oob_count
    sw zero, 0(t0)
    ret

# ----------------------------------------------------------------------------
# mem_read(a0 = paddr) -> a0 = word value, a1 = ok (1 valid, 0 out-of-bounds)
# ----------------------------------------------------------------------------
mem_read:
    lw t0, MEM_SIZE_BYTES
    bgeu a0, t0, _mr_oob
    andi t1, a0, -4          # align to 4-byte word boundary
    la t2, main_mem_words
    add t2, t2, t1
    lw a0, 0(t2)
    li a1, 1
    ret
_mr_oob:
    la t0, mem_oob_count
    lw t1, 0(t0)
    addi t1, t1, 1
    sw t1, 0(t0)
    li a0, 0
    li a1, 0
    ret

# ----------------------------------------------------------------------------
# mem_write(a0 = paddr, a1 = value) -> a0 = ok (1 valid, 0 out-of-bounds)
# ----------------------------------------------------------------------------
mem_write:
    lw t0, MEM_SIZE_BYTES
    bgeu a0, t0, _mw_oob
    andi t1, a0, -4
    la t2, main_mem_words
    add t2, t2, t1
    sw a1, 0(t2)
    li a0, 1
    ret
_mw_oob:
    la t0, mem_oob_count
    lw t1, 0(t0)
    addi t1, t1, 1
    sw t1, 0(t0)
    li a0, 0
    ret
