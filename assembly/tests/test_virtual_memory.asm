# Unit Test: Virtual Memory, Page Table, Page Faults & Frame Exhaustion
.text
    j main
.include "../config.asm"
.include "../replacement.asm"
.include "../tlb.asm"
.include "../page_table.asm"
.include "../statistics.asm"
.include "../virtual_memory.asm"
.include "../cache.asm"

.data
str_pass: .asciz "PASS: test_virtual_memory (translation, page faults, frame FIFO)\n"
str_fail: .asciz "FAIL: test_virtual_memory\n"

.text
.globl main
main:
    # Use 3 physical frames to trigger frame eviction cleanly
    la t0, cfg_num_frames
    li t1, 3
    sw t1, 0(t0)
    la t0, cfg_tlb_enabled
    li t1, 1
    sw t1, 0(t0)

    jal stats_init
    jal tlb_init
    jal pt_init

    # 1. Access 0x014 (VPN 0, pre-mapped -> PFN 0): TLB MISS, PF=0, PA=0x014
    li a0, 0x014
    li a1, 1
    jal vm_translate
    li t0, 0x014
    bne a0, t0, _fail
    bnez a3, _fail           # TLB MISS (0)
    bnez a4, _fail           # PF = 0

    # 2. Access 0x018 (VPN 0 again): TLB HIT (1), PF=0, PA=0x018
    li a0, 0x018
    li a1, 2
    jal vm_translate
    li t0, 0x018
    bne a0, t0, _fail
    li t0, 1
    bne a3, t0, _fail
    bnez a4, _fail

    # 3. Access 0x244 (VPN 2, unmapped): Page Fault -> allocates PFN 2 -> PA=0x244
    li a0, 0x244
    li a1, 3
    jal vm_translate
    li t0, 0x244
    bne a0, t0, _fail
    li t0, 1
    bne a4, t0, _fail        # PF = 1

    # 4. Access 0x355 (VPN 3, frames 0..2 full): Page Fault -> evicts VPN 0 (PFN 0) -> PA=0x055!
    li a0, 0x355
    li a1, 4
    jal vm_translate
    li t0, 0x055
    bne a0, t0, _fail        # Page offset 0x55 preserved, PFN 0 reused!
    li t0, 1
    bne a4, t0, _fail

    # 5. Re-access 0x010 (VPN 0 was evicted from both PT and TLB): must Page Fault!
    li a0, 0x010
    li a1, 5
    jal vm_translate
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
