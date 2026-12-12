# Unit Test: Direct-Mapped Cache
.text
    j main
.include "../config.asm"
.include "../replacement.asm"
.include "../cache.asm"

.data
str_pass: .asciz "PASS: test_cache_direct (miss->hit->dirty->conflict eviction)\n"
str_fail: .asciz "FAIL: test_cache_direct\n"

.text
.globl main
main:
    # Configure 8-line Direct-Mapped
    la t0, cfg_cache_org
    sw zero, 0(t0)
    la t0, cfg_cache_lines
    li t1, 8
    sw t1, 0(t0)
    jal cache_init

    # 1. Read 0x000 -> MISS, set=0, way=0, tag=0, evict=0
    li a0, 0x000
    li a1, 0
    li a2, 1
    jal cache_access
    bnez a0, _fail
    bnez a1, _fail
    bnez a4, _fail

    # 2. Write 0x004 (same 16B block) -> HIT, set=0, evict=0
    li a0, 0x004
    li a1, 1
    li a2, 2
    jal cache_access
    li t0, 1
    bne a0, t0, _fail
    bnez a1, _fail

    # 3. Read 0x080 (block 8 -> set=0, tag=1) -> MISS + EVICT!
    li a0, 0x080
    li a1, 0
    li a2, 3
    jal cache_access
    bnez a0, _fail
    bnez a1, _fail
    li t0, 1
    bne a3, t0, _fail
    bne a4, t0, _fail

    # 4. Read 0x000 again -> MISS + EVICT (was evicted by 0x080)
    li a0, 0x000
    li a1, 0
    li a2, 4
    jal cache_access
    bnez a0, _fail
    li t0, 1
    bne a4, t0, _fail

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
