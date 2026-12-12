# Unit Test: TLB Lookup, Insert, LRU Replacement, and Invalidation
.text
    j main
.include "../config.asm"
.include "../replacement.asm"
.include "../tlb.asm"

.data
str_pass: .asciz "PASS: test_tlb (lookup, insert, LRU eviction, invalidation)\n"
str_fail: .asciz "FAIL: test_tlb\n"

.text
.globl main
main:
    la t0, cfg_tlb_size
    li t1, 2                 # small 2-entry TLB to test eviction cleanly
    sw t1, 0(t0)
    la t0, cfg_repl_policy
    li t1, 1                 # LRU
    sw t1, 0(t0)
    jal tlb_init

    # Miss on VPN 10
    li a0, 10
    li a1, 1
    jal tlb_lookup
    bgez a0, _fail

    # Insert VPN 10 -> PFN 3 (seq 1) and VPN 20 -> PFN 4 (seq 2)
    li a0, 10
    li a1, 3
    li a2, 1
    jal tlb_insert

    li a0, 20
    li a1, 4
    li a2, 2
    jal tlb_insert

    # Hit VPN 10 at seq 3 (makes VPN 20 LRU)
    li a0, 10
    li a1, 3
    jal tlb_lookup
    li t0, 3
    bne a0, t0, _fail

    # Insert VPN 30 -> PFN 5 (seq 4): must evict VPN 20, keep VPN 10
    li a0, 30
    li a1, 5
    li a2, 4
    jal tlb_insert

    li a0, 10
    li a1, 5
    jal tlb_lookup
    li t0, 3
    bne a0, t0, _fail

    li a0, 20
    li a1, 6
    jal tlb_lookup
    bgez a0, _fail

    # Invalidate VPN 10 -> subsequent lookup must miss
    li a0, 10
    jal tlb_invalidate_vpn
    li a0, 10
    li a1, 7
    jal tlb_lookup
    bgez a0, _fail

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
