# Unit Test: Trace Input & Main Memory
.text
    j main
.include "../config.asm"
.include "../trace_input.asm"
.include "../main_memory.asm"

.data
str_pass: .asciz "PASS: test_trace & main_memory (all checks passed)\n"
str_fail: .asciz "FAIL: test_trace\n"

.text
.globl main
main:
    jal mem_init
    jal trace_select

    # Check trace 0 count == 20
    lw t0, active_trace_count
    li t1, 20
    bne t0, t1, _fail

    # Check request 6 (index 6 -> op=1, va=0x018, wdata=42)
    li a0, 6
    jal trace_get
    li t0, 1
    bne a0, t0, _fail
    li t0, 0x018
    bne a1, t0, _fail
    li t0, 42
    bne a2, t0, _fail

    # Check main_memory write & read back, plus OOB guard
    li a0, 0x100
    li a1, 12345
    jal mem_write
    li t0, 1
    bne a0, t0, _fail

    li a0, 0x100
    jal mem_read
    li t0, 12345
    bne a0, t0, _fail
    li t0, 1
    bne a1, t0, _fail

    # OOB read (0x2000 >= 2048) must return ok=0
    li a0, 0x2000
    jal mem_read
    bnez a1, _fail

    la a0, str_pass
    li a7, 4
    ecall
    li a7, 10
    ecall

_fail:
    la a0, str_fail
    li a7, 4
    ecall
    li a0, 1
    li a7, 93
    ecall
