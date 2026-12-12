# ============================================================================
# trace_input.asm - Memory Access Trace Provider
# ============================================================================
# Encoding:
#   Operation: 0 = READ ('R'), 1 = WRITE ('W')
#   Virtual address: 32-bit byte address (page size = 256B -> VPN = VA >> 8)
#   Write data: 32-bit integer (ignored on reads)
# ============================================================================

.data
.align 2

# Active trace pointers (populated by trace_select)
active_trace_count: .word 0
active_ops_ptr:     .word 0
active_vaddr_ptr:   .word 0
active_wdata_ptr:   .word 0

# ----------------------------------------------------------------------------
# Trace 0: Sequential Access (20 requests)
# Checks spatial locality across 16-byte cache blocks and page boundary 0x100.
# ----------------------------------------------------------------------------
t0_count: .word 20
t0_ops:   .word 0,0,0,0, 0,0,1,0, 0,0,0,0, 0,0,0,0, 0,1,0,0
t0_vaddr: .word 0x000,0x004,0x008,0x00C, 0x010,0x014,0x018,0x01C, 0x020,0x024,0x028,0x02C, 0x100,0x104,0x108,0x10C, 0x110,0x114,0x118,0x11C
t0_wdata: .word 0,0,0,0, 0,0,42,0, 0,0,0,0, 0,0,0,0, 0,99,0,0

# ----------------------------------------------------------------------------
# Trace 1: Repeated Access (20 requests)
# Small working set accessed repeatedly with reads and writes.
# ----------------------------------------------------------------------------
t1_count: .word 20
t1_ops:   .word 0,0,1,0, 0,0,0,1, 0,0,0,0, 1,0,0,0, 0,0,0,0
t1_vaddr: .word 0x100,0x104,0x108,0x110, 0x100,0x104,0x108,0x114, 0x100,0x108,0x110,0x114, 0x104,0x100,0x108,0x110, 0x100,0x104,0x108,0x114
t1_wdata: .word 0,0,25,0, 0,0,0,77, 0,0,0,0, 88,0,0,0, 0,0,0,0

# ----------------------------------------------------------------------------
# Trace 2: Conflict Access (20 requests)
# Addresses 0x000, 0x080, 0x100, 0x180 all map to Set 0 in an 8-line DM cache!
# Direct-Mapped suffers severe conflict misses; 2-Way & FA relieve conflicts.
# ----------------------------------------------------------------------------
t2_count: .word 20
t2_ops:   .word 0,0,0,0, 0,0,0,0, 1,0,0,0, 0,0,0,0, 0,1,0,0
t2_vaddr: .word 0x000,0x080,0x000,0x080, 0x100,0x180,0x000,0x080, 0x004,0x084,0x100,0x180, 0x000,0x080,0x104,0x184, 0x000,0x080,0x100,0x180
t2_wdata: .word 0,0,0,0, 0,0,0,0, 15,0,0,0, 0,0,0,0, 0,31,0,0

# ----------------------------------------------------------------------------
# Trace 3: FIFO vs LRU Differentiator (16 requests)
# On a 2-way Set 0: A(0x000), B(0x080), A(0x000 - hit!), C(0x100 - miss).
# FIFO evicts A (oldest inserted); LRU evicts B (least recently used).
# ----------------------------------------------------------------------------
t3_count: .word 16
t3_ops:   .word 0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,0
t3_vaddr: .word 0x000,0x080,0x000,0x100, 0x000,0x080,0x000,0x180, 0x000,0x100,0x000,0x080, 0x000,0x100,0x000,0x080
t3_wdata: .word 0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,0

# ----------------------------------------------------------------------------
# Trace 4: Random-like & VM Stress (24 requests)
# Accesses VPNs 0..7 across non-contiguous offsets, triggering page faults,
# TLB misses/replacements, and cache evictions.
# ----------------------------------------------------------------------------
t4_count: .word 24
t4_ops:   .word 0,0,1,0, 0,0,0,1, 0,0,0,0, 1,0,0,0, 0,1,0,0, 0,0,0,0
t4_vaddr: .word 0x010,0x320,0x140,0x560, 0x324,0x680,0x210,0x450, 0x320,0x7A0,0x564,0x214, 0x014,0x684,0x454,0x7A4, 0x144,0x328,0x568,0x218, 0x7A8,0x688,0x458,0x018
t4_wdata: .word 0,0,55,0, 0,0,0,66, 0,0,0,0, 77,0,0,0, 0,88,0,0, 0,0,0,0

.text
# ----------------------------------------------------------------------------
# trace_select() -> selects active trace arrays based on cfg_trace_id
# ----------------------------------------------------------------------------
trace_select:
    lw t0, cfg_trace_id
    li t1, 1
    beq t0, t1, _ts_t1
    li t1, 2
    beq t0, t1, _ts_t2
    li t1, 3
    beq t0, t1, _ts_t3
    li t1, 4
    beq t0, t1, _ts_t4
_ts_t0:
    lw t2, t0_count
    la t3, t0_ops
    la t4, t0_vaddr
    la t5, t0_wdata
    j _ts_store
_ts_t1:
    lw t2, t1_count
    la t3, t1_ops
    la t4, t1_vaddr
    la t5, t1_wdata
    j _ts_store
_ts_t2:
    lw t2, t2_count
    la t3, t2_ops
    la t4, t2_vaddr
    la t5, t2_wdata
    j _ts_store
_ts_t3:
    lw t2, t3_count
    la t3, t3_ops
    la t4, t3_vaddr
    la t5, t3_wdata
    j _ts_store
_ts_t4:
    lw t2, t4_count
    la t3, t4_ops
    la t4, t4_vaddr
    la t5, t4_wdata
_ts_store:
    sw t2, active_trace_count, t6
    sw t3, active_ops_ptr, t6
    sw t4, active_vaddr_ptr, t6
    sw t5, active_wdata_ptr, t6
    ret

# ----------------------------------------------------------------------------
# trace_get(a0 = index) -> a0 = op, a1 = vaddr, a2 = wdata
# ----------------------------------------------------------------------------
trace_get:
    slli t0, a0, 2
    lw t1, active_ops_ptr
    add t1, t1, t0
    lw a0, 0(t1)

    lw t2, active_vaddr_ptr
    add t2, t2, t0
    lw a1, 0(t2)

    lw t3, active_wdata_ptr
    add t3, t3, t0
    lw a2, 0(t3)
    ret
