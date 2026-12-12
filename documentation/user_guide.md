# User Guide

## Prerequisites
- **Java Runtime (JRE 8+)** and **RARS 1.6** (`rars1_6.jar`)
- **Python 3.10+** with `tkinter` (built-in on Windows/macOS) and `matplotlib`:
  ```powershell
  python -m pip install -r visualizer/requirements.txt
  ```

## Running the Assembly Simulator Directly in RARS
1. Open `rars1_6.jar`.
2. Go to **File -> Open** and select `assembly/main.asm`.
3. Ensure **Settings -> Assemble all files in directory** is **UNCHECKED** (`main.asm` already includes every module via `.include`).
4. Optional: edit `assembly/config.asm` (`cfg_trace_id`, `cfg_cache_org`, `cfg_repl_policy`, `cfg_tlb_enabled`, `cfg_cache_lines`).
5. Click **Assemble** (`F3`) and **Go** (`F5`).
6. RARS prints the summary to the **Run I/O** console and writes `summary.csv`, `events.csv`, and `tables.csv` to `visualizer/results/`.

## Using the Python Visualization Dashboard
1. Run:
   ```powershell
   python visualizer/app.py
   ```
2. **Dataset Selector (Top Right):** Switch between the current run (`visualizer/results/`) and any of the 16 Phase 15 RARS experiments.
3. **Live RARS Runner Bar:** Choose `Trace`, `Org`, `Policy`, `Lines`, and `TLB`, then click **Run in RARS** to execute RV32I assembly live and refresh the dashboard. *(If RARS isn't auto-detected, click **RARS .jar** to locate `rars1_6.jar`.)*
4. **Tabs:**
   - **Overview & Pipeline:** KPI cards + interactive `< Prev` / `Play` / `Next >` stepper highlighting each request's path and address bit fields.
   - **Hardware Tables:** Final Cache Array, TLB, and Page Table state exported by RISC-V.
   - **Access Event Log:** Filter misses/faults/writes or double-click a row to inspect it in the Pipeline tab.
   - **Phase 15 Experiments & Charts:** Interactive comparison charts + **Export All Charts (PNG)** into `visualizer/results/charts/`.
