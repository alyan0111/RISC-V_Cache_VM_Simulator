# Test Plan & Phase 15 Experimental Results

## 1. Unit Tests (`assembly/tests/*.asm`)
All 6 self-checking RV32I unit tests execute under RARS (`java -jar rars1_6.jar nc sm se1 <test.asm>`):

| Test File | Coverage | Status |
|---|---|---|
| `test_trace.asm` | Trace selection, request decoding, memory R/W & OOB check | PASS |
| `test_cache_direct.asm` | Direct-Mapped miss->hit, dirty write, conflict eviction | PASS |
| `test_cache_associative.asm` | 2-Way & Fully Associative conflict elimination | PASS |
| `test_replacement.asm` | FIFO vs LRU differentiation on identical 2-Way Set 0 sequence | PASS |
| `test_tlb.asm` | TLB lookup, insert, LRU eviction, and invalidation | PASS |
| `test_virtual_memory.asm` | VPN/offset split, PT hit, page fault, FIFO frame eviction | PASS |

## 2. Validation Invariants
- `cache_hits + cache_misses == cache_accesses == total_requests`
- When TLB enabled: `tlb_hits + tlb_misses == tlb_accesses == total_requests` and `pt_walks == tlb_misses`
- When TLB disabled: `tlb_accesses == 0` and `pt_walks == total_requests`
- Page offset bits (`VA & 0xFF`) equal `PA & 0xFF` on every request

## 3. Observed Phase 15 RARS Results

| Group | Configuration | Cache Hit % | TLB Hit % | Page Faults | Evictions | Cache AMAT | System AMAT |
|---|---|---:|---:|---:|---:|---:|---:|
| Exp A (Organization) | Direct-Mapped (Conflict) | 0.00% | 90.00% | 0 | 19 | 21.00 | 22.00 |
| Exp A (Organization) | 2-Way Set-Assoc (Conflict) | 20.00% | 90.00% | 0 | 14 | 17.00 | 18.00 |
| Exp A (Organization) | Fully Associative (Conflict) | 80.00% | 90.00% | 0 | 0 | 5.00 | 6.00 |
| Exp B (Replacement) | FIFO (2-Way Set 0) | 25.00% | 87.50% | 0 | 10 | 16.00 | 17.25 |
| Exp B (Replacement) | LRU (2-Way Set 0) | 43.75% | 87.50% | 0 | 7 | 12.25 | 13.50 |
| Exp C (TLB Impact) | TLB Disabled (Repeated) | 90.00% | 0.00% | 0 | 0 | 3.00 | 13.00 |
| Exp C (TLB Impact) | TLB Enabled (Repeated) | 90.00% | 95.00% | 0 | 0 | 3.00 | 3.50 |
| Exp C (TLB Impact) | TLB Disabled (VM Stress) | 33.33% | 0.00% | 6 | 10 | 14.33 | 49.33 |
| Exp C (TLB Impact) | TLB Enabled (VM Stress) | 33.33% | 8.33% | 6 | 10 | 14.33 | 48.50 |
| Exp D (Locality) | Sequential | 75.00% | 90.00% | 0 | 0 | 6.00 | 7.00 |
| Exp D (Locality) | Repeated | 90.00% | 95.00% | 0 | 0 | 3.00 | 3.50 |
| Exp D (Locality) | Conflict | 20.00% | 90.00% | 0 | 14 | 17.00 | 18.00 |
| Exp D (Locality) | Random-like | 33.33% | 8.33% | 6 | 10 | 14.33 | 48.50 |
| Exp E (Capacity) | 4 Lines (64B) | 12.50% | 8.33% | 6 | 17 | 18.50 | 52.67 |
| Exp E (Capacity) | 8 Lines (128B) | 33.33% | 8.33% | 6 | 10 | 14.33 | 48.50 |
| Exp E (Capacity) | 16 Lines (256B) | 66.67% | 8.33% | 6 | 0 | 7.67 | 41.84 |
