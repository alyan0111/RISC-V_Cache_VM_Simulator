# ============================================================================
# output.asm - Console Summary & CSV File Exporter (RARS Syscalls)
# ============================================================================
# Exports three CSV files directly from RISC-V assembly:
#   1. summary.csv - Configuration, counters, rates, and AMAT
#   2. events.csv  - Per-request translation & cache lookup log
#   3. tables.csv  - Final snapshot of Cache, TLB, and Page Table
#
# Uses pure RV32I formatting routines (no RV32M div/rem).
# ============================================================================

.data
.align 2

# Current event record populated by main.asm each trace iteration
cur_ev_req:     .word 0
cur_ev_op:      .word 0
cur_ev_va:      .word 0
cur_ev_vpn:     .word 0
cur_ev_poff:    .word 0
cur_ev_pa:      .word 0
cur_ev_tlb:     .word 0
cur_ev_pf:      .word 0
cur_ev_cset:    .word 0
cur_ev_cway:    .word 0
cur_ev_ctag:    .word 0
cur_ev_chit:    .word 0
cur_ev_evict:   .word 0
cur_ev_wdata:   .word 0

# Output buffers
out_buf_ptr:    .word 0
out_buf_len:    .word 0
out_buf:        .space 16384
event_buf_len:  .word 0
event_buf:      .space 16384

# Candidate output paths (project root CWD, assembly/ CWD, or fallback CWD)
p_sum_1: .asciz "visualizer/results/summary.csv"
p_sum_2: .asciz "../visualizer/results/summary.csv"
p_sum_3: .asciz "summary.csv"

p_evt_1: .asciz "visualizer/results/events.csv"
p_evt_2: .asciz "../visualizer/results/events.csv"
p_evt_3: .asciz "events.csv"

p_tbl_1: .asciz "visualizer/results/tables.csv"
p_tbl_2: .asciz "../visualizer/results/tables.csv"
p_tbl_3: .asciz "tables.csv"

# String literals
str_sum_hdr:   .asciz "metric,value\n"
str_evt_hdr:   .asciz "request,operation,virtual_address,vpn,page_offset,physical_address,tlb_result,page_fault,cache_set,cache_way,cache_tag,cache_result,eviction,write_data\n"
str_tbl_hdr:   .asciz "section,index,way,valid,tag_or_vpn,block_or_pfn,dirty,repl_seq,last_used_seq\n"

str_hit:       .asciz "HIT"
str_miss:      .asciz "MISS"
str_bypass:    .asciz "BYPASS"
str_org_dm:    .asciz "Direct-Mapped"
str_org_2w:    .asciz "2-Way Set-Associative"
str_org_fa:    .asciz "Fully Associative"
str_pol_fifo:  .asciz "FIFO"
str_pol_lru:   .asciz "LRU"

str_sec_cache: .asciz "CACHE"
str_sec_tlb:   .asciz "TLB"
str_sec_pt:    .asciz "PAGE_TABLE"

k_trace_id:    .asciz "trace_id,"
k_cache_org:   .asciz "cache_org,"
k_repl_pol:    .asciz "repl_policy,"
k_tlb_en:      .asciz "tlb_enabled,"
k_clines:      .asciz "cache_lines,"
k_cways:       .asciz "cache_ways,"
k_csets:       .asciz "cache_sets,"
k_bsize:       .asciz "block_size,"
k_psize:       .asciz "page_size,"
k_tsize:       .asciz "tlb_size,"
k_nframes:     .asciz "num_frames,"
k_cap:         .asciz "cache_capacity_bytes,"
k_totreq:      .asciz "total_requests,"
k_reads:       .asciz "reads,"
k_writes:      .asciz "writes,"
k_tlbacc:      .asciz "tlb_accesses,"
k_tlbhit:      .asciz "tlb_hits,"
k_tlbmiss:     .asciz "tlb_misses,"
k_ptwalks:     .asciz "pt_walks,"
k_pfaults:     .asciz "page_faults,"
k_cacc:        .asciz "cache_accesses,"
k_chit:        .asciz "cache_hits,"
k_cmiss:       .asciz "cache_misses,"
k_evict:       .asciz "evictions,"
k_chr:         .asciz "cache_hit_rate,"
k_cmr:         .asciz "cache_miss_rate,"
k_thr:         .asciz "tlb_hit_rate,"
k_tmr:         .asciz "tlb_miss_rate,"
k_pfr:         .asciz "page_fault_rate,"
k_camat:       .asciz "cache_amat_cycles,"
k_samat:       .asciz "system_amat_cycles,"

str_banner:    .asciz "=== RISC-V Cache & Virtual Memory Simulator ===\n"
str_saved:     .asciz "Results exported (summary.csv, events.csv, tables.csv).\n"
str_warn_io:   .asciz "Warning: Could not open output file.\n"

.align 2
num_scratch:   .space 16

.text
# ----------------------------------------------------------------------------
# Internal buffer writer helpers (target buffer set via out_buf_ptr/out_buf_len)
# ----------------------------------------------------------------------------
_buf_use_out:
    la t0, out_buf
    la t1, out_buf_ptr
    sw t0, 0(t1)
    la t1, out_buf_len
    sw zero, 0(t1)
    ret

_buf_use_events:
    la t0, event_buf
    la t1, out_buf_ptr
    sw t0, 0(t1)
    la t1, event_buf_len
    lw t2, 0(t1)
    la t1, out_buf_len
    sw t2, 0(t1)
    ret

_buf_sync_events_len:
    lw t0, out_buf_len
    la t1, event_buf_len
    sw t0, 0(t1)
    ret

_buf_putc:                   # a0 = byte
    lw t0, out_buf_len
    li t1, 16380
    bge t0, t1, _bp_skip
    lw t2, out_buf_ptr
    add t2, t2, t0
    sb a0, 0(t2)
    addi t0, t0, 1
    la t3, out_buf_len
    sw t0, 0(t3)
_bp_skip:
    ret

_buf_puts:                   # a0 = null-terminated string
    addi sp, sp, -8
    sw ra, 4(sp)
    sw s0, 0(sp)
    mv s0, a0
_bps_loop:
    lbu a0, 0(s0)
    beqz a0, _bps_done
    jal _buf_putc
    addi s0, s0, 1
    j _bps_loop
_bps_done:
    lw s0, 0(sp)
    lw ra, 4(sp)
    addi sp, sp, 8
    ret

_buf_putu:                   # a0 = unsigned int
    addi sp, sp, -12
    sw ra, 8(sp)
    sw s0, 4(sp)
    sw s1, 0(sp)

    bnez a0, _bpu_nz
    li a0, '0'
    jal _buf_putc
    j _bpu_done
_bpu_nz:
    la s0, num_scratch
    li s1, 0
_bpu_div:
    beqz a0, _bpu_emit
    li a1, 10
    jal _divu                # a0 = quot, a1 = rem
    addi t0, a1, '0'
    add t1, s0, s1
    sb t0, 0(t1)
    addi s1, s1, 1
    j _bpu_div
_bpu_emit:
    addi s1, s1, -1
    bltz s1, _bpu_done
    add t1, s0, s1
    lbu a0, 0(t1)
    jal _buf_putc
    j _bpu_emit
_bpu_done:
    lw s1, 0(sp)
    lw s0, 4(sp)
    lw ra, 8(sp)
    addi sp, sp, 12
    ret

_buf_puthex:                 # a0 = unsigned int -> "0x" + >=4 uppercase hex digits
    addi sp, sp, -12
    sw ra, 8(sp)
    sw s0, 4(sp)
    sw s1, 0(sp)

    mv s0, a0
    li a0, '0'
    jal _buf_putc
    li a0, 'x'
    jal _buf_putc

    # Decide 4 or 8 digits
    li t0, 0x10000
    li s1, 12                # shift start = 12 (4 digits)
    bltu s0, t0, _bph_loop
    li s1, 28                # shift start = 28 (8 digits)
_bph_loop:
    bltz s1, _bph_done
    srl t0, s0, s1
    andi t0, t0, 0xF
    li t1, 10
    blt t0, t1, _bph_digit
    addi a0, t0, 55          # 'A' - 10
    j _bph_emit
_bph_digit:
    addi a0, t0, '0'
_bph_emit:
    jal _buf_putc
    addi s1, s1, -4
    j _bph_loop
_bph_done:
    lw s1, 0(sp)
    lw s0, 4(sp)
    lw ra, 8(sp)
    addi sp, sp, 12
    ret

_buf_putx100:                # a0 = fixed-point * 100
    addi sp, sp, -12
    sw ra, 8(sp)
    sw s0, 4(sp)
    sw s1, 0(sp)

    li a1, 100
    jal _divu                # a0 = int part, a1 = frac (0..99)
    mv s1, a1
    jal _buf_putu
    li a0, '.'
    jal _buf_putc

    mv a0, s1
    li a1, 10
    jal _divu                # a0 = tens, a1 = ones
    mv s0, a1
    addi a0, a0, '0'
    jal _buf_putc
    addi a0, s0, '0'
    jal _buf_putc

    lw s1, 0(sp)
    lw s0, 4(sp)
    lw ra, 8(sp)
    addi sp, sp, 12
    ret

_buf_comma:
    li a0, ','
    j _buf_putc

_buf_nl:
    li a0, '\n'
    j _buf_putc

# ----------------------------------------------------------------------------
# _flush_to_file(a0 = path1, a1 = path2, a2 = path3)
# Writes out_buf_ptr[0..out_buf_len-1] to the first openable path.
# ----------------------------------------------------------------------------
_flush_to_file:
    addi sp, sp, -20
    sw ra, 16(sp)
    sw s0, 12(sp)
    sw s1, 8(sp)
    sw s2, 4(sp)

    mv s0, a0
    mv s1, a1
    mv s2, a2

    mv a0, s0
    li a1, 1
    li a7, 1024
    ecall
    bgez a0, _ftf_write

    mv a0, s1
    li a1, 1
    li a7, 1024
    ecall
    bgez a0, _ftf_write

    mv a0, s2
    li a1, 1
    li a7, 1024
    ecall
    bgez a0, _ftf_write

    la a0, str_warn_io
    li a7, 4
    ecall
    j _ftf_done

_ftf_write:
    mv t0, a0                # fd
    mv a0, t0
    lw a1, out_buf_ptr
    lw a2, out_buf_len
    li a7, 64
    ecall

    mv a0, t0
    li a7, 57
    ecall

_ftf_done:
    lw s2, 4(sp)
    lw s1, 8(sp)
    lw s0, 12(sp)
    lw ra, 16(sp)
    addi sp, sp, 20
    ret

# ----------------------------------------------------------------------------
# output_events_init() - Initializes event_buf with CSV header
# ----------------------------------------------------------------------------
output_events_init:
    addi sp, sp, -4
    sw ra, 0(sp)
    la t0, event_buf_len
    sw zero, 0(t0)
    jal _buf_use_events
    la a0, str_evt_hdr
    jal _buf_puts
    jal _buf_sync_events_len
    lw ra, 0(sp)
    addi sp, sp, 4
    ret

# ----------------------------------------------------------------------------
# output_append_event() - Appends cur_ev_* row into event_buf
# ----------------------------------------------------------------------------
output_append_event:
    addi sp, sp, -4
    sw ra, 0(sp)

    jal _buf_use_events

    lw a0, cur_ev_req
    jal _buf_putu
    jal _buf_comma

    lw t0, cur_ev_op
    li a0, 'R'
    beqz t0, _oae_op_ok
    li a0, 'W'
_oae_op_ok:
    jal _buf_putc
    jal _buf_comma

    lw a0, cur_ev_va
    jal _buf_puthex
    jal _buf_comma

    lw a0, cur_ev_vpn
    jal _buf_putu
    jal _buf_comma

    lw a0, cur_ev_poff
    jal _buf_puthex
    jal _buf_comma

    lw a0, cur_ev_pa
    jal _buf_puthex
    jal _buf_comma

    lw t0, cur_ev_tlb
    beqz t0, _oae_tlb_miss
    li t1, 1
    beq t0, t1, _oae_tlb_hit
    la a0, str_bypass
    j _oae_tlb_emit
_oae_tlb_miss:
    la a0, str_miss
    j _oae_tlb_emit
_oae_tlb_hit:
    la a0, str_hit
_oae_tlb_emit:
    jal _buf_puts
    jal _buf_comma

    lw a0, cur_ev_pf
    jal _buf_putu
    jal _buf_comma

    lw a0, cur_ev_cset
    jal _buf_putu
    jal _buf_comma

    lw a0, cur_ev_cway
    jal _buf_putu
    jal _buf_comma

    lw a0, cur_ev_ctag
    jal _buf_puthex
    jal _buf_comma

    lw t0, cur_ev_chit
    la a0, str_miss
    beqz t0, _oae_ch_emit
    la a0, str_hit
_oae_ch_emit:
    jal _buf_puts
    jal _buf_comma

    lw a0, cur_ev_evict
    jal _buf_putu
    jal _buf_comma

    lw a0, cur_ev_wdata
    jal _buf_putu
    jal _buf_nl

    jal _buf_sync_events_len
    lw ra, 0(sp)
    addi sp, sp, 4
    ret

# ----------------------------------------------------------------------------
# _write_kv_u(a0 = key_str, a1 = uint_val)
# ----------------------------------------------------------------------------
_write_kv_u:
    addi sp, sp, -8
    sw ra, 4(sp)
    sw a1, 0(sp)
    jal _buf_puts
    lw a0, 0(sp)
    jal _buf_putu
    jal _buf_nl
    lw ra, 4(sp)
    addi sp, sp, 8
    ret

_write_kv_x100:
    addi sp, sp, -8
    sw ra, 4(sp)
    sw a1, 0(sp)
    jal _buf_puts
    lw a0, 0(sp)
    jal _buf_putx100
    jal _buf_nl
    lw ra, 4(sp)
    addi sp, sp, 8
    ret

# ----------------------------------------------------------------------------
# _export_summary() - Formats summary.csv and prints summary to console
# ----------------------------------------------------------------------------
_export_summary:
    addi sp, sp, -4
    sw ra, 0(sp)

    jal _buf_use_out
    la a0, str_sum_hdr
    jal _buf_puts

    la a0, k_trace_id
    lw a1, cfg_trace_id
    jal _write_kv_u

    la a0, k_cache_org
    jal _buf_puts
    lw t0, cfg_cache_org
    beqz t0, _es_dm
    li t1, 1
    beq t0, t1, _es_2w
    la a0, str_org_fa
    j _es_org_put
_es_dm:
    la a0, str_org_dm
    j _es_org_put
_es_2w:
    la a0, str_org_2w
_es_org_put:
    jal _buf_puts
    jal _buf_nl

    la a0, k_repl_pol
    jal _buf_puts
    lw t0, cfg_repl_policy
    la a0, str_pol_fifo
    beqz t0, _es_pol_put
    la a0, str_pol_lru
_es_pol_put:
    jal _buf_puts
    jal _buf_nl

    la a0, k_tlb_en
    lw a1, cfg_tlb_enabled
    jal _write_kv_u

    la a0, k_clines
    lw a1, cfg_cache_lines
    jal _write_kv_u

    la a0, k_cways
    lw a1, cache_num_ways
    jal _write_kv_u

    la a0, k_csets
    lw a1, cache_num_sets
    jal _write_kv_u

    la a0, k_bsize
    lw a1, cfg_block_size
    jal _write_kv_u

    la a0, k_psize
    lw a1, cfg_page_size
    jal _write_kv_u

    la a0, k_tsize
    lw a1, cfg_tlb_size
    jal _write_kv_u

    la a0, k_nframes
    lw a1, cfg_num_frames
    jal _write_kv_u

    lw a0, cfg_cache_lines
    lw a1, cfg_block_size
    jal _mulu
    mv a1, a0
    la a0, k_cap
    jal _write_kv_u

    la a0, k_totreq
    lw a1, stat_total_requests
    jal _write_kv_u
    la a0, k_reads
    lw a1, stat_reads
    jal _write_kv_u
    la a0, k_writes
    lw a1, stat_writes
    jal _write_kv_u

    la a0, k_tlbacc
    lw a1, stat_tlb_accesses
    jal _write_kv_u
    la a0, k_tlbhit
    lw a1, stat_tlb_hits
    jal _write_kv_u
    la a0, k_tlbmiss
    lw a1, stat_tlb_misses
    jal _write_kv_u
    la a0, k_ptwalks
    lw a1, stat_pt_walks
    jal _write_kv_u
    la a0, k_pfaults
    lw a1, stat_page_faults
    jal _write_kv_u

    la a0, k_cacc
    lw a1, stat_cache_accesses
    jal _write_kv_u
    la a0, k_chit
    lw a1, stat_cache_hits
    jal _write_kv_u
    la a0, k_cmiss
    lw a1, stat_cache_misses
    jal _write_kv_u
    la a0, k_evict
    lw a1, stat_evictions
    jal _write_kv_u

    la a0, k_chr
    lw a1, stat_cache_hit_rate_x100
    jal _write_kv_x100
    la a0, k_cmr
    lw a1, stat_cache_miss_rate_x100
    jal _write_kv_x100
    la a0, k_thr
    lw a1, stat_tlb_hit_rate_x100
    jal _write_kv_x100
    la a0, k_tmr
    lw a1, stat_tlb_miss_rate_x100
    jal _write_kv_x100
    la a0, k_pfr
    lw a1, stat_pf_rate_x100
    jal _write_kv_x100
    la a0, k_camat
    lw a1, stat_cache_amat_x100
    jal _write_kv_x100
    la a0, k_samat
    lw a1, stat_system_amat_x100
    jal _write_kv_x100

    # Null-terminate so console print works cleanly
    lw t0, out_buf_len
    la t1, out_buf
    add t1, t1, t0
    sb zero, 0(t1)

    la a0, str_banner
    li a7, 4
    ecall
    la a0, out_buf
    li a7, 4
    ecall

    la a0, p_sum_1
    la a1, p_sum_2
    la a2, p_sum_3
    jal _flush_to_file

    lw ra, 0(sp)
    addi sp, sp, 4
    ret

# ----------------------------------------------------------------------------
# _export_tables() - Exports final Cache, TLB, and Page Table snapshot
# ----------------------------------------------------------------------------
_export_tables:
    addi sp, sp, -20
    sw ra, 16(sp)
    sw s0, 12(sp)
    sw s1, 8(sp)
    sw s2, 4(sp)
    sw s3, 0(sp)

    jal _buf_use_out
    la a0, str_tbl_hdr
    jal _buf_puts

    # --- Section 1: CACHE ---
    li s0, 0                 # set = 0
    lw s1, cache_num_sets
_et_set_loop:
    bge s0, s1, _et_tlb_start
    li s2, 0                 # way = 0
    lw s3, cache_num_ways
_et_way_loop:
    bge s2, s3, _et_set_next

    la a0, str_sec_cache
    jal _buf_puts
    jal _buf_comma
    mv a0, s0
    jal _buf_putu
    jal _buf_comma
    mv a0, s2
    jal _buf_putu
    jal _buf_comma

    mv a0, s0
    mv a1, s3
    jal _mulu
    add a0, a0, s2
    jal _mul24
    la t0, cache_lines
    add t0, t0, a0           # line_ptr
    addi sp, sp, -4
    sw t0, 0(sp)

    lw a0, 0(t0)             # valid
    jal _buf_putu
    jal _buf_comma

    lw t0, 0(sp)
    lw a0, 4(t0)             # tag
    jal _buf_puthex
    jal _buf_comma

    lw t0, 0(sp)
    lw a0, 8(t0)             # block_id
    jal _buf_putu
    jal _buf_comma

    lw t0, 0(sp)
    lw a0, 12(t0)            # dirty
    jal _buf_putu
    jal _buf_comma

    lw t0, 0(sp)
    lw a0, 16(t0)            # inserted_seq
    jal _buf_putu
    jal _buf_comma

    lw t0, 0(sp)
    lw a0, 20(t0)            # last_used_seq
    jal _buf_putu
    jal _buf_nl

    addi sp, sp, 4
    addi s2, s2, 1
    j _et_way_loop
_et_set_next:
    addi s0, s0, 1
    j _et_set_loop

    # --- Section 2: TLB ---
_et_tlb_start:
    li s0, 0
    lw s1, cfg_tlb_size
_et_tlb_loop:
    bge s0, s1, _et_pt_start
    la a0, str_sec_tlb
    jal _buf_puts
    jal _buf_comma
    mv a0, s0
    jal _buf_putu
    jal _buf_comma
    li a0, 0
    jal _buf_putu
    jal _buf_comma

    slli t0, s0, 4
    la t1, tlb_table
    add t0, t1, t0
    addi sp, sp, -4
    sw t0, 0(sp)

    lw a0, 0(t0)             # valid
    jal _buf_putu
    jal _buf_comma

    lw t0, 0(sp)
    lw a0, 4(t0)             # vpn
    jal _buf_puthex
    jal _buf_comma

    lw t0, 0(sp)
    lw a0, 8(t0)             # pfn
    jal _buf_putu
    jal _buf_comma

    li a0, 0
    jal _buf_putu
    jal _buf_comma

    lw t0, 0(sp)
    lw a0, 12(t0)            # repl_seq
    jal _buf_putu
    jal _buf_comma

    li a0, 0
    jal _buf_putu
    jal _buf_nl

    addi sp, sp, 4
    addi s0, s0, 1
    j _et_tlb_loop

    # --- Section 3: PAGE_TABLE ---
_et_pt_start:
    li s0, 0
    lw s1, PT_MAX_ENTRIES
_et_pt_loop:
    bge s0, s1, _et_flush
    la a0, str_sec_pt
    jal _buf_puts
    jal _buf_comma
    mv a0, s0
    jal _buf_putu
    jal _buf_comma
    li a0, 0
    jal _buf_putu
    jal _buf_comma

    slli t0, s0, 4
    la t1, pt_table
    add t0, t1, t0
    addi sp, sp, -4
    sw t0, 0(sp)

    lw a0, 0(t0)             # valid
    jal _buf_putu
    jal _buf_comma

    lw t0, 0(sp)
    lw a0, 4(t0)             # vpn
    jal _buf_puthex
    jal _buf_comma

    lw t0, 0(sp)
    lw a0, 8(t0)             # pfn
    jal _buf_putu
    jal _buf_comma

    li a0, 0
    jal _buf_putu
    jal _buf_comma

    lw t0, 0(sp)
    lw a0, 12(t0)            # alloc_seq
    jal _buf_putu
    jal _buf_comma

    li a0, 0
    jal _buf_putu
    jal _buf_nl

    addi sp, sp, 4
    addi s0, s0, 1
    j _et_pt_loop

_et_flush:
    la a0, p_tbl_1
    la a1, p_tbl_2
    la a2, p_tbl_3
    jal _flush_to_file

    lw s3, 0(sp)
    lw s2, 4(sp)
    lw s1, 8(sp)
    lw s0, 12(sp)
    lw ra, 16(sp)
    addi sp, sp, 20
    ret

# ----------------------------------------------------------------------------
# output_write_all() - Exports summary.csv, events.csv, and tables.csv
# ----------------------------------------------------------------------------
output_write_all:
    addi sp, sp, -4
    sw ra, 0(sp)

    jal _export_summary

    jal _buf_use_events
    la a0, p_evt_1
    la a1, p_evt_2
    la a2, p_evt_3
    jal _flush_to_file

    jal _export_tables

    la a0, str_saved
    li a7, 4
    ecall

    lw ra, 0(sp)
    addi sp, sp, 4
    ret
