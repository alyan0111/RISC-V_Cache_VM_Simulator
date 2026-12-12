# Unit Test: FIFO vs LRU Replacement Policies (2-Way Set 0)
.text
    j main
.include "../config.asm"
.include "../replacement.asm"
.include "../cache.asm"

.data
str_pass: .asciz "PASS: test_replacement (FIFO evicts A; LRU evicts B)\n"
str_fail: .asciz "FAIL: test_replacement\n"

.text
.globl main
main:
    # Sequence on 2-Way Set 0: A(0x000), B(0x080), A(0x000 HIT), C(0x100), A(0x000)
    # Under FIFO: C evicts A (oldest inserted) -> final A is MISS!
    # Under LRU:  C evicts B (least recently used) -> final A is HIT!

    # --- Test FIFO (cfg_repl_policy = 0) ---
    la t0, cfg_cache_org
    li t1, 1
    sw t1, 0(t0)
    la t0, cfg_repl_policy
    sw zero, 0(t0)
    jal cache_init

    li a0, 0x000
    li a1, 0
    li a2, 1
    jal cache_access
    li a0, 0x080
    li a1, 0
    li a2, 2
    jal cache_access
    li a0, 0x000
    li a1, 0
    li a2, 3
    jal cache_access         # HIT on A
    li t0, 1
    bne a0, t0, _fail

    li a0, 0x100
    li a1, 0
    li a2, 4
    jal cache_access         # MISS on C -> evicts way 0 (A)
    bnez a2, _fail           # victim way must be 0

    li a0, 0x000
    li a1, 0
    li a2, 5
    jal cache_access         # Must MISS under FIFO
    bnez a0, _fail

    # --- Test LRU (cfg_repl_policy = 1) ---
    la t0, cfg_repl_policy
    li t1, 1
    sw t1, 0(t0)
    jal cache_init

    li a0, 0x000
    li a1, 0
    li a2, 1
    jal cache_access
    li a0, 0x080
    li a1, 0
    li a2, 2
    jal cache_access
    li a0, 0x000
    li a1, 0
    li a2, 3
    jal cache_access         # HIT on A (refreshes A's last_used_seq = 3)
    li t0, 1
    bne a0, t0, _fail

    li a0, 0x100
    li a1, 0
    li a2, 4
    jal cache_access         # MISS on C -> evicts way 1 (B)
    li t0, 1
    bne a2, t0, _fail        # victim way must be 1

    li a0, 0x000
    li a1, 0
    li a2, 5
    jal cache_access         # Must HIT under LRU!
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
