# Unit Test: 2-Way Set-Associative and Fully Associative Cache
.text
    j main
.include "../config.asm"
.include "../replacement.asm"
.include "../cache.asm"

.data
str_pass: .asciz "PASS: test_cache_associative (2-Way & Fully Associative)\n"
str_fail: .asciz "FAIL: test_cache_associative\n"

.text
.globl main
main:
    # --- Part A: 2-Way Set-Associative (8 lines = 4 sets * 2 ways) ---
    la t0, cfg_cache_org
    li t1, 1
    sw t1, 0(t0)
    la t0, cfg_cache_lines
    li t1, 8
    sw t1, 0(t0)
    jal cache_init

    # Access 0x000 (Set 0 Way 0 MISS), 0x080 (Set 0 Way 1 MISS), then 0x000 (HIT!)
    li a0, 0x000
    li a1, 0
    li a2, 1
    jal cache_access
    bnez a0, _fail
    bnez a2, _fail           # way 0

    li a0, 0x080
    li a1, 0
    li a2, 2
    jal cache_access
    bnez a0, _fail
    li t0, 1
    bne a2, t0, _fail        # way 1
    bnez a4, _fail           # no eviction!

    li a0, 0x000
    li a1, 0
    li a2, 3
    jal cache_access
    li t0, 1
    bne a0, t0, _fail        # HIT!

    # --- Part B: Fully Associative (8 lines = 1 set * 8 ways) ---
    la t0, cfg_cache_org
    li t1, 2
    sw t1, 0(t0)
    jal cache_init

    # Load 4 addresses all mapping to Set 0 in DM: 0x000, 0x080, 0x100, 0x180
    li a0, 0x000
    li a1, 0
    li a2, 1
    jal cache_access
    li a0, 0x080
    li a1, 0
    li a2, 2
    jal cache_access
    li a0, 0x100
    li a1, 0
    li a2, 3
    jal cache_access
    li a0, 0x180
    li a1, 0
    li a2, 4
    jal cache_access
    bnez a4, _fail

    # Re-access 0x000 -> MUST HIT in Fully Associative!
    li a0, 0x000
    li a1, 0
    li a2, 5
    jal cache_access
    li t0, 1
    bne a0, t0, _fail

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
