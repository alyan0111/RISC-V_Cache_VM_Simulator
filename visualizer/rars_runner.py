"""
rars_runner.py - Invokes RARS to execute the RISC-V RV32I simulator.

This module never performs cache, TLB, or virtual memory simulation in Python.
It only updates configuration constants in assembly/config.asm, invokes RARS
on assembly/main.asm, and organizes the resulting RARS-exported CSV files.
"""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path
from typing import Any


PROJECT_ROOT = Path(__file__).resolve().parent.parent
ASSEMBLY_DIR = PROJECT_ROOT / "assembly"
CONFIG_PATH = ASSEMBLY_DIR / "config.asm"
MAIN_ASM = ASSEMBLY_DIR / "main.asm"
RESULTS_DIR = PROJECT_ROOT / "visualizer" / "results"
EXPERIMENTS_DIR = RESULTS_DIR / "experiments"


CONFIG_TEMPLATE = """# ============================================================================
# config.asm - Simulator Configuration Parameters (RV32I / RARS)
# ============================================================================
# Edit these values directly in RARS (or via the Python RARS Launcher) to test
# different cache organizations, replacement policies, TLB states, and traces.
# ============================================================================

.data
.align 2

# Trace selection:
#   0 = Sequential Access (spatial locality)
#   1 = Repeated Access (temporal locality + reads/writes)
#   2 = Conflict Access (blocks mapping to Set 0 in Direct-Mapped)
#   3 = Replacement Policy Differentiator (FIFO vs LRU on Set 0)
#   4 = Random-like & VM Stress (TLB evictions + page faults)
cfg_trace_id:           .word {trace_id}

# Cache organization:
#   0 = Direct-Mapped (ways = 1)
#   1 = 2-Way Set-Associative (ways = 2)
#   2 = Fully Associative (ways = cfg_cache_lines)
cfg_cache_org:          .word {cache_org}

# Replacement policy (used for 2-Way, Fully Associative, and TLB):
#   0 = FIFO (First-In, First-Out)
#   1 = LRU  (Least Recently Used)
cfg_repl_policy:        .word {repl_policy}

# TLB enable flag:
#   0 = Disabled (every access walks page table)
#   1 = Enabled
cfg_tlb_enabled:        .word {tlb_enabled}

# Geometry parameters (powers of two; max cache lines = 16, max TLB = 8, max frames = 8):
cfg_cache_lines:        .word {cache_lines}
cfg_block_size:         .word 16
cfg_page_size:          .word 256
cfg_tlb_size:           .word 4
cfg_num_frames:         .word 8

# Timing assumptions for AMAT estimation (cycles):
cfg_cache_hit_cycles:   .word 1
cfg_cache_miss_penalty: .word 20
cfg_tlb_miss_penalty:   .word 10
cfg_page_fault_penalty: .word 100
"""


PHASE15_EXPERIMENTS: list[dict[str, Any]] = [
    # Experiment A: Cache Organization (Conflict trace, 128B capacity, LRU, TLB on)
    {"id": "expA_dm", "group": "A: Organization", "label": "Direct-Mapped", "trace_id": 2, "cache_org": 0, "repl_policy": 1, "tlb_enabled": 1, "cache_lines": 8},
    {"id": "expA_2way", "group": "A: Organization", "label": "2-Way Set-Assoc", "trace_id": 2, "cache_org": 1, "repl_policy": 1, "tlb_enabled": 1, "cache_lines": 8},
    {"id": "expA_fa", "group": "A: Organization", "label": "Fully Assoc", "trace_id": 2, "cache_org": 2, "repl_policy": 1, "tlb_enabled": 1, "cache_lines": 8},

    # Experiment B: Replacement Policy (Replacement differentiator trace, 2-Way, 8 lines)
    {"id": "expB_fifo", "group": "B: Replacement", "label": "FIFO", "trace_id": 3, "cache_org": 1, "repl_policy": 0, "tlb_enabled": 1, "cache_lines": 8},
    {"id": "expB_lru", "group": "B: Replacement", "label": "LRU", "trace_id": 3, "cache_org": 1, "repl_policy": 1, "tlb_enabled": 1, "cache_lines": 8},

    # Experiment C: TLB Impact (Repeated access & VM stress, 2-Way, LRU, 8 lines)
    {"id": "expC_tlb_off", "group": "C: TLB Impact", "label": "TLB Disabled (Rep)", "trace_id": 1, "cache_org": 1, "repl_policy": 1, "tlb_enabled": 0, "cache_lines": 8},
    {"id": "expC_tlb_on", "group": "C: TLB Impact", "label": "TLB Enabled (Rep)", "trace_id": 1, "cache_org": 1, "repl_policy": 1, "tlb_enabled": 1, "cache_lines": 8},
    {"id": "expC_vm_tlb_off", "group": "C: TLB Impact", "label": "TLB Disabled (VM)", "trace_id": 4, "cache_org": 1, "repl_policy": 1, "tlb_enabled": 0, "cache_lines": 8},
    {"id": "expC_vm_tlb_on", "group": "C: TLB Impact", "label": "TLB Enabled (VM)", "trace_id": 4, "cache_org": 1, "repl_policy": 1, "tlb_enabled": 1, "cache_lines": 8},

    # Experiment D: Access Pattern / Locality (2-Way, LRU, 8 lines, TLB on)
    {"id": "expD_sequential", "group": "D: Locality", "label": "Sequential", "trace_id": 0, "cache_org": 1, "repl_policy": 1, "tlb_enabled": 1, "cache_lines": 8},
    {"id": "expD_repeated", "group": "D: Locality", "label": "Repeated", "trace_id": 1, "cache_org": 1, "repl_policy": 1, "tlb_enabled": 1, "cache_lines": 8},
    {"id": "expD_conflict", "group": "D: Locality", "label": "Conflict", "trace_id": 2, "cache_org": 1, "repl_policy": 1, "tlb_enabled": 1, "cache_lines": 8},
    {"id": "expD_random", "group": "D: Locality", "label": "Random-like", "trace_id": 4, "cache_org": 1, "repl_policy": 1, "tlb_enabled": 1, "cache_lines": 8},

    # Experiment E: Cache Capacity (Random-like trace, 2-Way, LRU, TLB on)
    {"id": "expE_4lines", "group": "E: Capacity", "label": "4 Lines (64B)", "trace_id": 4, "cache_org": 1, "repl_policy": 1, "tlb_enabled": 1, "cache_lines": 4},
    {"id": "expE_8lines", "group": "E: Capacity", "label": "8 Lines (128B)", "trace_id": 4, "cache_org": 1, "repl_policy": 1, "tlb_enabled": 1, "cache_lines": 8},
    {"id": "expE_16lines", "group": "E: Capacity", "label": "16 Lines (256B)", "trace_id": 4, "cache_org": 1, "repl_policy": 1, "tlb_enabled": 1, "cache_lines": 16},
]


def find_rars_jar(explicit_path: str | Path | None = None) -> Path | None:
    candidates: list[Path] = []
    if explicit_path:
        candidates.append(Path(explicit_path))
    candidates.extend([
        PROJECT_ROOT / "rars1_6.jar",
        PROJECT_ROOT / "rars.jar",
        Path.home() / "Downloads" / "rars1_6.jar",
        Path.home() / "Downloads" / "rars.jar",
    ])
    for c in candidates:
        if c.exists() and c.is_file():
            return c
    return None


def write_config_asm(
    trace_id: int = 0,
    cache_org: int = 0,
    repl_policy: int = 1,
    tlb_enabled: int = 1,
    cache_lines: int = 8,
) -> None:
    content = CONFIG_TEMPLATE.format(
        trace_id=trace_id,
        cache_org=cache_org,
        repl_policy=repl_policy,
        tlb_enabled=tlb_enabled,
        cache_lines=cache_lines,
    )
    CONFIG_PATH.write_text(content, encoding="utf-8")


def run_rars_simulation(
    rars_jar: str | Path | None = None,
    trace_id: int = 0,
    cache_org: int = 0,
    repl_policy: int = 1,
    tlb_enabled: int = 1,
    cache_lines: int = 8,
) -> str:
    jar = find_rars_jar(rars_jar)
    if jar is None:
        raise FileNotFoundError(
            "RARS jar (rars1_6.jar / rars.jar) not found. "
            "Place it in the project folder or Downloads, or select it in the UI."
        )

    RESULTS_DIR.mkdir(parents=True, exist_ok=True)
    write_config_asm(
        trace_id=trace_id,
        cache_org=cache_org,
        repl_policy=repl_policy,
        tlb_enabled=tlb_enabled,
        cache_lines=cache_lines,
    )

    cmd = ["java", "-jar", str(jar), "nc", "sm", "se1", str(MAIN_ASM)]
    proc = subprocess.run(
        cmd,
        cwd=str(PROJECT_ROOT),
        capture_output=True,
        text=True,
        timeout=30,
    )
    if proc.returncode != 0:
        raise RuntimeError(
            f"RARS simulation failed (exit {proc.returncode}):\n{proc.stderr or proc.stdout}"
        )
    return proc.stdout


def run_all_phase15_experiments(rars_jar: str | Path | None = None) -> list[dict[str, Any]]:
    """Run all Phase 15 configurations in RARS and save each run's CSVs."""
    jar = find_rars_jar(rars_jar)
    if jar is None:
        raise FileNotFoundError("RARS jar not found.")

    EXPERIMENTS_DIR.mkdir(parents=True, exist_ok=True)
    original_cfg = CONFIG_PATH.read_text(encoding="utf-8")
    manifest: list[dict[str, Any]] = []

    try:
        for exp in PHASE15_EXPERIMENTS:
            run_rars_simulation(
                rars_jar=jar,
                trace_id=exp["trace_id"],
                cache_org=exp["cache_org"],
                repl_policy=exp["repl_policy"],
                tlb_enabled=exp["tlb_enabled"],
                cache_lines=exp["cache_lines"],
            )
            dest = EXPERIMENTS_DIR / exp["id"]
            dest.mkdir(parents=True, exist_ok=True)
            for fname in ("summary.csv", "events.csv", "tables.csv"):
                shutil.copy2(RESULTS_DIR / fname, dest / fname)
            manifest.append(exp)
    finally:
        # Restore default config and run once so visualizer/results/ holds default run
        CONFIG_PATH.write_text(original_cfg, encoding="utf-8")
        subprocess.run(
            ["java", "-jar", str(jar), "nc", "sm", "se1", str(MAIN_ASM)],
            cwd=str(PROJECT_ROOT),
            capture_output=True,
            text=True,
            timeout=30,
        )

    (EXPERIMENTS_DIR / "manifest.json").write_text(
        json.dumps(manifest, indent=2),
        encoding="utf-8",
    )
    return manifest


if __name__ == "__main__":
    out = run_all_phase15_experiments()
    print(f"Completed {len(out)} RARS Phase 15 experiments in {EXPERIMENTS_DIR}")
