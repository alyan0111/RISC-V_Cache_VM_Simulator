# RISC-V RV32I Cache & Virtual Memory Simulator

An educational Computer Organization and Architecture (COA) simulator where **all simulation algorithms run in pure RISC-V RV32I assembly (RARS)** and **Python provides an interactive visualization dashboard and performance charts**.

## Highlights

- **Pure RV32I Assembly Engine (`assembly/`):** Uses base RV32I instructions (including shift-add multiplication and restoring division) with zero simulation logic in Python.
- **Unified Memory Hierarchy:**
  - Software-managed **Page Table** (256-byte pages, page-fault detection, physical frame allocation, and FIFO frame replacement with TLB invalidation).
  - Configurable **TLB** (FIFO or LRU replacement, or bypass mode when disabled).
  - Parameterized **Cache** supporting **Direct-Mapped**, **2-Way Set-Associative**, and **Fully Associative** organizations with **FIFO** and **LRU** replacement and dirty-bit tracking.
- **Interactive Python Dashboard (`visualizer/app.py`):**
  - **Overview & Pipeline:** 6 KPI cards + step-by-step interactive memory-access pipeline diagram driven directly by RARS `events.csv`.
  - **Hardware Tables:** Live Cache Array, TLB, and Page Table snapshots exported from RISC-V memory (`tables.csv`).
  - **Access Event Log:** Filterable per-request log with double-click jump to the pipeline diagram.
  - **Phase 15 Experiments & Charts:** 16 pre-run RARS configurations across 5 COA experiments (Organization, Replacement, TLB Impact, Locality, Capacity) + one-click PNG export and live RARS execution.

## Quick Start

### 1. Run the RISC-V Simulator in RARS
- **RARS GUI:** Open `assembly/main.asm` in RARS 1.6 and click **Assemble & Run** *(do not enable "Assemble all files in directory", because `main.asm` uses `.include`)*.
- **CLI:**
  ```powershell
  java -jar rars1_6.jar nc sm se1 assembly/main.asm
  ```
  Outputs `summary.csv`, `events.csv`, and `tables.csv` to `visualizer/results/`.

### 2. Launch the Visualization Dashboard
```powershell
python -m pip install -r visualizer/requirements.txt
python visualizer/app.py
```

### 3. Run Unit Tests & Phase 15 Experiments
- Unit tests (`assembly/tests/*.asm`): run each file in RARS (`nc sm se1`).
- Batch experiments:
  ```powershell
  python visualizer/rars_runner.py
  ```

## Project Structure
- `assembly/` — RV32I simulator modules (`main.asm`, `config.asm`, `trace_input.asm`, `main_memory.asm`, `replacement.asm`, `tlb.asm`, `page_table.asm`, `cache.asm`, `virtual_memory.asm`, `statistics.asm`, `output.asm`) and `tests/`.
- `visualizer/` — `app.py`, `parser.py`, `charts.py`, `rars_runner.py`, `requirements.txt`, and `results/`.
- `test_traces/` — Reference CSV memory traces (`sequential`, `repeated`, `conflict`, `replacement`, `random_like`).
- `documentation/` — Proposal, architecture, algorithms, test plan, and user guide.
