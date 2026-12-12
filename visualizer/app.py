"""
app.py - RISC-V Cache & Virtual Memory Simulator Visualization GUI

Presentation layer only: reads CSV outputs produced by the RISC-V RV32I
assembly simulator (RARS). Optionally triggers live RARS runs via
rars_runner.py without performing any simulation logic in Python.
"""

from __future__ import annotations

import ctypes
import math
import tkinter as tk
from pathlib import Path
from tkinter import filedialog, messagebox, ttk
from typing import Any

from matplotlib.backends.backend_tkagg import FigureCanvasTkAgg

from charts import (
    BG_CARD,
    BG_DARK,
    C_AMBER,
    C_BLUE,
    C_EMERALD,
    C_ROSE,
    C_VIOLET,
    GRID_COLOR,
    TEXT_MAIN,
    TEXT_MUTED,
    build_figure,
    export_all_charts,
)
from parser import TRACE_NAMES, SimulationData, load_experiments_manifest, load_simulation_dir
from rars_runner import (
    EXPERIMENTS_DIR,
    RESULTS_DIR,
    find_rars_jar,
    run_all_phase15_experiments,
    run_rars_simulation,
)


BG_ELEV = "#162032"
BG_ROW_ALT = "#182336"


class SimulatorApp(tk.Tk):
    def __init__(self) -> None:
        super().__init__()
        self.title("RISC-V RV32I Cache & Virtual Memory Simulator")
        self.geometry("1340x840")
        self.minsize(1200, 720)
        self.configure(bg=BG_DARK)

        self.sim: SimulationData | None = None
        self.experiments: list[dict[str, Any]] = []
        self.rars_jar_path: Path | None = find_rars_jar()
        self.current_event_idx: int = 0
        self.is_playing: bool = False
        self._play_job: str | None = None
        self._chart_canvas: FigureCanvasTkAgg | None = None

        self._configure_styles()
        self._build_header()
        self._build_live_bar()
        self._build_tabs()
        self._build_status_bar()

        self.refresh_all_data(RESULTS_DIR)

    # ------------------------------------------------------------------
    # Styling
    # ------------------------------------------------------------------
    def _configure_styles(self) -> None:
        style = ttk.Style(self)
        style.theme_use("clam")

        style.configure(".", background=BG_DARK, foreground=TEXT_MAIN, font=("Segoe UI", 9))
        style.configure("TFrame", background=BG_DARK)
        style.configure("Card.TFrame", background=BG_CARD)
        style.configure("TLabel", background=BG_DARK, foreground=TEXT_MAIN)
        style.configure("Muted.TLabel", background=BG_DARK, foreground=TEXT_MUTED)
        style.configure("Card.TLabel", background=BG_CARD, foreground=TEXT_MAIN)

        style.configure(
            "TNotebook",
            background=BG_DARK,
            borderwidth=0,
            tabmargins=[6, 4, 6, 0],
        )
        style.configure(
            "TNotebook.Tab",
            background=BG_CARD,
            foreground=TEXT_MUTED,
            padding=[16, 8],
            font=("Segoe UI", 9, "bold"),
            borderwidth=0,
        )
        style.map(
            "TNotebook.Tab",
            background=[("selected", BG_ELEV), ("active", "#263349")],
            foreground=[("selected", C_BLUE), ("active", TEXT_MAIN)],
        )

        style.configure(
            "Treeview",
            background=BG_CARD,
            fieldbackground=BG_CARD,
            foreground=TEXT_MAIN,
            rowheight=26,
            borderwidth=0,
            font=("Consolas", 9),
        )
        style.configure(
            "Treeview.Heading",
            background=BG_ELEV,
            foreground=C_BLUE,
            font=("Segoe UI", 9, "bold"),
            relief="flat",
            padding=[6, 6],
        )
        style.map(
            "Treeview",
            background=[("selected", "#274166")],
            foreground=[("selected", TEXT_MAIN)],
        )

        style.configure(
            "TCombobox",
            fieldbackground=BG_CARD,
            background=BG_ELEV,
            foreground=TEXT_MAIN,
            arrowcolor=TEXT_MAIN,
            bordercolor=GRID_COLOR,
            padding=4,
        )
        style.map(
            "TCombobox",
            fieldbackground=[("readonly", BG_CARD)],
            foreground=[("readonly", TEXT_MAIN)],
        )

    # ------------------------------------------------------------------
    # Top Header & Live RARS Controls
    # ------------------------------------------------------------------
    def _build_header(self) -> None:
        hdr = tk.Frame(self, bg=BG_ELEV)
        hdr.pack(fill="x", padx=0, pady=0)

        left = tk.Frame(hdr, bg=BG_ELEV)
        left.pack(side="left", padx=18, pady=10)
        tk.Label(
            left,
            text="RISC-V RV32I Cache & Virtual Memory Simulator",
            bg=BG_ELEV,
            fg=TEXT_MAIN,
            font=("Segoe UI", 14, "bold"),
        ).pack(anchor="w")
        tk.Label(
            left,
            text="Engine: Pure RV32I Assembly (RARS)   |   Presentation: Python + Matplotlib",
            bg=BG_ELEV,
            fg=TEXT_MUTED,
            font=("Segoe UI", 9),
        ).pack(anchor="w")

        right = tk.Frame(hdr, bg=BG_ELEV)
        right.pack(side="right", padx=18)

        tk.Label(right, text="Dataset:", bg=BG_ELEV, fg=TEXT_MUTED, font=("Segoe UI", 9)).pack(side="left", padx=(0, 6))
        self.dataset_var = tk.StringVar()
        self.dataset_combo = ttk.Combobox(right, textvariable=self.dataset_var, state="readonly", width=28)
        self.dataset_combo.pack(side="left", padx=(0, 8))
        self.dataset_combo.bind("<<ComboboxSelected>>", self._on_dataset_selected)

        self._make_btn(right, "Browse", self._on_browse_folder, bg="#263349").pack(side="left", padx=(0, 6))
        self._make_btn(right, "Reload", lambda: self.refresh_all_data(self.sim.source_dir if self.sim else RESULTS_DIR), bg="#263349").pack(side="left")

    def _build_live_bar(self) -> None:
        bar = tk.Frame(self, bg=BG_DARK, pady=7)
        bar.pack(fill="x", padx=16)

        inner = tk.Frame(bar, bg=BG_CARD, highlightbackground=GRID_COLOR, highlightthickness=1, padx=12, pady=6)
        inner.pack(fill="x")

        tk.Label(inner, text="LIVE RARS RUNNER", bg=BG_CARD, fg=C_BLUE, font=("Segoe UI", 9, "bold")).pack(side="left", padx=(0, 12))

        self.var_trace = tk.StringVar(value="0: Sequential Access")
        self.var_org = tk.StringVar(value="Direct-Mapped")
        self.var_pol = tk.StringVar(value="LRU")
        self.var_lines = tk.StringVar(value="8")
        self.var_tlb = tk.StringVar(value="Enabled")

        self._add_labeled_combo(inner, "Trace", self.var_trace, [f"{k}: {v}" for k, v in TRACE_NAMES.items()], width=18)
        self._add_labeled_combo(inner, "Org", self.var_org, ["Direct-Mapped", "2-Way Set-Associative", "Fully Associative"], width=16)
        self._add_labeled_combo(inner, "Policy", self.var_pol, ["FIFO", "LRU"], width=4)
        self._add_labeled_combo(inner, "Lines", self.var_lines, ["4", "8", "16"], width=3)
        self._add_labeled_combo(inner, "TLB", self.var_tlb, ["Enabled", "Disabled"], width=7)

        self.run_btn = self._make_btn(inner, "Run in RARS", self._on_run_rars, bg="#0284C7", fg="#FFFFFF", bold=True)
        self.run_btn.pack(side="right", padx=(6, 0))

        self.jar_btn = self._make_btn(inner, "RARS .jar", self._on_select_jar, bg="#263349")
        self.jar_btn.pack(side="right", padx=(6, 0))

    def _add_labeled_combo(self, parent: tk.Widget, label: str, var: tk.StringVar, values: list[str], width: int) -> None:
        tk.Label(parent, text=f"{label}:", bg=BG_CARD, fg=TEXT_MUTED, font=("Segoe UI", 9)).pack(side="left", padx=(4, 3))
        cb = ttk.Combobox(parent, textvariable=var, values=values, state="readonly", width=width)
        cb.pack(side="left", padx=(0, 8))

    def _make_btn(
        self,
        parent: tk.Widget,
        text: str,
        command: Any,
        bg: str = "#334155",
        fg: str = TEXT_MAIN,
        bold: bool = False,
    ) -> tk.Button:
        font = ("Segoe UI", 9, "bold") if bold else ("Segoe UI", 9)
        return tk.Button(
            parent,
            text=text,
            command=command,
            bg=bg,
            fg=fg,
            activebackground="#38BDF8",
            activeforeground="#0F172A",
            relief="flat",
            bd=0,
            padx=11,
            pady=4,
            cursor="hand2",
            font=font,
        )

    # ------------------------------------------------------------------
    # Tabs
    # ------------------------------------------------------------------
    def _build_tabs(self) -> None:
        self.notebook = ttk.Notebook(self)
        self.notebook.pack(fill="both", expand=True, padx=16, pady=(2, 8))

        self.tab_overview = tk.Frame(self.notebook, bg=BG_DARK)
        self.tab_tables = tk.Frame(self.notebook, bg=BG_DARK)
        self.tab_events = tk.Frame(self.notebook, bg=BG_DARK)
        self.tab_charts = tk.Frame(self.notebook, bg=BG_DARK)

        self.notebook.add(self.tab_overview, text="  Overview & Pipeline  ")
        self.notebook.add(self.tab_tables, text="  Hardware Tables (Cache / TLB / PT)  ")
        self.notebook.add(self.tab_events, text="  Access Event Log  ")
        self.notebook.add(self.tab_charts, text="  Phase 15 Experiments & Charts  ")

        self._build_overview_tab()
        self._build_tables_tab()
        self._build_events_tab()
        self._build_charts_tab()

    # --- TAB 1: Overview & Pipeline ---
    def _build_overview_tab(self) -> None:
        # 1. KPI Cards Row
        kpi_row = tk.Frame(self.tab_overview, bg=BG_DARK)
        kpi_row.pack(fill="x", pady=(10, 8))
        self.kpi_cards: list[tuple[tk.Label, tk.Label, tk.Frame]] = []

        specs = [
            ("TOTAL REQUESTS", C_BLUE),
            ("CACHE HIT RATE", C_EMERALD),
            ("TLB HIT RATE", C_VIOLET),
            ("PAGE FAULTS", C_ROSE),
            ("CACHE AMAT", C_AMBER),
            ("SYSTEM AMAT", C_BLUE),
        ]
        for idx, (title, accent) in enumerate(specs):
            kpi_row.columnconfigure(idx, weight=1, uniform="kpi")
            card = tk.Frame(kpi_row, bg=BG_CARD, highlightbackground=GRID_COLOR, highlightthickness=1)
            card.grid(row=0, column=idx, sticky="nsew", padx=(0 if idx == 0 else 6, 0))
            stripe = tk.Frame(card, bg=accent, height=3)
            stripe.pack(fill="x")
            tk.Label(card, text=title, bg=BG_CARD, fg=TEXT_MUTED, font=("Segoe UI", 8, "bold")).pack(anchor="w", padx=12, pady=(8, 2))
            val_lbl = tk.Label(card, text="-", bg=BG_CARD, fg=TEXT_MAIN, font=("Segoe UI", 18, "bold"))
            val_lbl.pack(anchor="w", padx=12)
            sub_lbl = tk.Label(card, text="-", bg=BG_CARD, fg=TEXT_MUTED, font=("Segoe UI", 8))
            sub_lbl.pack(anchor="w", padx=12, pady=(2, 9))
            self.kpi_cards.append((val_lbl, sub_lbl, stripe))

        # 2. Configuration Pill Strip
        cfg_box = tk.Frame(self.tab_overview, bg=BG_CARD, highlightbackground=GRID_COLOR, highlightthickness=1, padx=12, pady=8)
        cfg_box.pack(fill="x", pady=(0, 8))
        self.cfg_strip_lbl = tk.Label(
            cfg_box,
            text="Configuration: -",
            bg=BG_CARD,
            fg=TEXT_MAIN,
            font=("Consolas", 9),
            anchor="w",
        )
        self.cfg_strip_lbl.pack(fill="x")

        # 3. Interactive Memory-Access Pipeline Diagram
        pipe_card = tk.Frame(self.tab_overview, bg=BG_CARD, highlightbackground=GRID_COLOR, highlightthickness=1)
        pipe_card.pack(fill="both", expand=True)

        top_bar = tk.Frame(pipe_card, bg=BG_ELEV, padx=12, pady=7)
        top_bar.pack(fill="x")
        tk.Label(
            top_bar,
            text="Interactive Memory-Access Flow (from RISC-V events.csv)",
            bg=BG_ELEV,
            fg=TEXT_MAIN,
            font=("Segoe UI", 10, "bold"),
        ).pack(side="left")

        ctrl = tk.Frame(top_bar, bg=BG_ELEV)
        ctrl.pack(side="right")
        self._make_btn(ctrl, "|<", lambda: self._jump_event(0)).pack(side="left", padx=2)
        self._make_btn(ctrl, "< Prev", lambda: self._step_event(-1)).pack(side="left", padx=2)
        self.play_btn = self._make_btn(ctrl, "Play", self._toggle_play, bg="#0284C7", bold=True)
        self.play_btn.pack(side="left", padx=4)
        self._make_btn(ctrl, "Next >", lambda: self._step_event(1)).pack(side="left", padx=2)
        self._make_btn(ctrl, ">|", lambda: self._jump_event(len(self.sim.events) - 1 if self.sim else 0)).pack(side="left", padx=2)

        self.req_counter_lbl = tk.Label(ctrl, text="Req 0 / 0", bg=BG_ELEV, fg=C_BLUE, font=("Consolas", 10, "bold"))
        self.req_counter_lbl.pack(side="left", padx=(10, 0))

        self.pipe_canvas = tk.Canvas(pipe_card, bg=BG_DARK, height=260, highlightthickness=0)
        self.pipe_canvas.pack(fill="both", expand=True, padx=12, pady=(10, 6))
        self.pipe_canvas.bind("<Configure>", lambda _e: self._draw_pipeline())

        self.bit_strip_lbl = tk.Label(
            pipe_card,
            text="",
            bg=BG_ELEV,
            fg=TEXT_MAIN,
            font=("Consolas", 9),
            padx=12,
            pady=9,
            anchor="w",
        )
        self.bit_strip_lbl.pack(fill="x", padx=12, pady=(0, 10))

    # --- TAB 2: Hardware Tables ---
    def _build_tables_tab(self) -> None:
        top = tk.Frame(self.tab_tables, bg=BG_DARK)
        top.pack(fill="both", expand=True, pady=(10, 6))

        # Cache Array Table
        cache_card = tk.Frame(top, bg=BG_CARD, highlightbackground=GRID_COLOR, highlightthickness=1)
        cache_card.pack(fill="both", expand=True, pady=(0, 8))
        ch = tk.Frame(cache_card, bg=BG_ELEV, padx=12, pady=6)
        ch.pack(fill="x")
        tk.Label(ch, text="Cache Array State", bg=BG_ELEV, fg=TEXT_MAIN, font=("Segoe UI", 10, "bold")).pack(side="left")
        self.cache_occ_lbl = tk.Label(ch, text="", bg=BG_ELEV, fg=C_BLUE, font=("Consolas", 9))
        self.cache_occ_lbl.pack(side="right")

        self.cache_tree = self._make_tree(
            cache_card,
            ("set", "way", "valid", "tag", "block_id", "dirty", "inserted_seq", "last_used_seq"),
            ("Set", "Way", "Valid", "Tag", "Block ID", "Dirty", "Inserted Seq", "Last Used Seq"),
            (70, 70, 70, 110, 100, 70, 120, 120),
            height=9,
        )

        # Bottom split: TLB + Page Table
        bot = tk.Frame(self.tab_tables, bg=BG_DARK)
        bot.pack(fill="both", expand=True)
        bot.columnconfigure(0, weight=1)
        bot.columnconfigure(1, weight=1)
        bot.rowconfigure(0, weight=1)

        tlb_card = tk.Frame(bot, bg=BG_CARD, highlightbackground=GRID_COLOR, highlightthickness=1)
        tlb_card.grid(row=0, column=0, sticky="nsew", padx=(0, 6))
        th = tk.Frame(tlb_card, bg=BG_ELEV, padx=12, pady=6)
        th.pack(fill="x")
        tk.Label(th, text="TLB Entries", bg=BG_ELEV, fg=TEXT_MAIN, font=("Segoe UI", 10, "bold")).pack(side="left")
        self.tlb_occ_lbl = tk.Label(th, text="", bg=BG_ELEV, fg=C_VIOLET, font=("Consolas", 9))
        self.tlb_occ_lbl.pack(side="right")
        self.tlb_tree = self._make_tree(
            tlb_card,
            ("slot", "valid", "vpn", "pfn", "repl_seq"),
            ("Slot", "Valid", "VPN (Hex)", "PFN", "Repl Seq"),
            (60, 60, 110, 70, 90),
            height=8,
        )

        pt_card = tk.Frame(bot, bg=BG_CARD, highlightbackground=GRID_COLOR, highlightthickness=1)
        pt_card.grid(row=0, column=1, sticky="nsew", padx=(6, 0))
        ph = tk.Frame(pt_card, bg=BG_ELEV, padx=12, pady=6)
        ph.pack(fill="x")
        tk.Label(ph, text="Page Table", bg=BG_ELEV, fg=TEXT_MAIN, font=("Segoe UI", 10, "bold")).pack(side="left")
        self.pt_occ_lbl = tk.Label(ph, text="", bg=BG_ELEV, fg=C_EMERALD, font=("Consolas", 9))
        self.pt_occ_lbl.pack(side="right")
        self.pt_tree = self._make_tree(
            pt_card,
            ("entry", "valid", "vpn", "pfn", "alloc_seq"),
            ("Entry", "Valid", "VPN (Hex)", "PFN", "Alloc Seq"),
            (65, 60, 110, 70, 90),
            height=8,
        )

    # --- TAB 3: Access Event Log ---
    def _build_events_tab(self) -> None:
        fbar = tk.Frame(self.tab_events, bg=BG_CARD, highlightbackground=GRID_COLOR, highlightthickness=1, padx=12, pady=8)
        fbar.pack(fill="x", pady=(10, 8))

        tk.Label(fbar, text="Filter:", bg=BG_CARD, fg=TEXT_MUTED, font=("Segoe UI", 9)).pack(side="left", padx=(0, 6))
        self.ev_filter_var = tk.StringVar(value="All Requests")
        cb = ttk.Combobox(
            fbar,
            textvariable=self.ev_filter_var,
            values=["All Requests", "Cache Misses Only", "TLB Misses Only", "Page Faults Only", "Writes Only", "Evictions Only"],
            state="readonly",
            width=22,
        )
        cb.pack(side="left", padx=(0, 14))
        cb.bind("<<ComboboxSelected>>", lambda _e: self._populate_events_table())

        tk.Label(fbar, text="Search Address / Req #:", bg=BG_CARD, fg=TEXT_MUTED, font=("Segoe UI", 9)).pack(side="left", padx=(0, 6))
        self.ev_search_var = tk.StringVar()
        self.ev_search_var.trace_add("write", lambda *_a: self._populate_events_table())
        ent = tk.Entry(
            fbar,
            textvariable=self.ev_search_var,
            bg=BG_DARK,
            fg=TEXT_MAIN,
            insertbackground=TEXT_MAIN,
            relief="flat",
            highlightbackground=GRID_COLOR,
            highlightthickness=1,
            width=18,
            font=("Consolas", 10),
        )
        ent.pack(side="left")

        tk.Label(
            fbar,
            text="Double-click any row to inspect it in the Pipeline Diagram",
            bg=BG_CARD,
            fg=TEXT_MUTED,
            font=("Segoe UI", 9),
        ).pack(side="right")

        card = tk.Frame(self.tab_events, bg=BG_CARD, highlightbackground=GRID_COLOR, highlightthickness=1)
        card.pack(fill="both", expand=True)
        self.events_tree = self._make_tree(
            card,
            ("req", "op", "va", "vpn", "poff", "pa", "tlb", "pf", "set", "way", "tag", "cache", "evict", "wdata"),
            ("#", "Op", "Virtual Addr", "VPN", "Offset", "Physical Addr", "TLB", "PF", "Set", "Way", "Tag", "Cache", "Evict", "WData"),
            (45, 42, 105, 50, 70, 105, 72, 42, 48, 48, 82, 72, 55, 65),
            height=18,
        )
        self.events_tree.bind("<Double-1>", self._on_event_row_double_click)

    # --- TAB 4: Phase 15 Experiments & Charts ---
    def _build_charts_tab(self) -> None:
        ctrl = tk.Frame(self.tab_charts, bg=BG_CARD, highlightbackground=GRID_COLOR, highlightthickness=1, padx=12, pady=8)
        ctrl.pack(fill="x", pady=(10, 8))

        tk.Label(ctrl, text="Chart View:", bg=BG_CARD, fg=TEXT_MUTED, font=("Segoe UI", 9)).pack(side="left", padx=(0, 8))
        self.chart_view_var = tk.StringVar(value="Executive Overview (All Experiments)")
        views = [
            "Executive Overview (All Experiments)",
            "Exp A: Cache Organization",
            "Exp B: Replacement Policy (FIFO vs LRU)",
            "Exp C: TLB Impact (On vs Off)",
            "Exp D: Locality & Access Patterns",
            "Exp E: Cache Capacity",
        ]
        cb = ttk.Combobox(ctrl, textvariable=self.chart_view_var, values=views, state="readonly", width=38)
        cb.pack(side="left", padx=(0, 10))
        cb.bind("<<ComboboxSelected>>", lambda _e: self._render_chart())

        self._make_btn(ctrl, "Export All Charts (PNG)", self._on_export_charts, bg="#059669", fg="#FFFFFF", bold=True).pack(side="right")
        self._make_btn(ctrl, "Re-run All 16 Experiments in RARS", self._on_rerun_experiments, bg="#263349").pack(side="right", padx=(0, 8))

        self.chart_host = tk.Frame(self.tab_charts, bg=BG_DARK)
        self.chart_host.pack(fill="both", expand=True)

        # Compact Experiment Comparison Table below chart
        tbl_card = tk.Frame(self.tab_charts, bg=BG_CARD, highlightbackground=GRID_COLOR, highlightthickness=1)
        tbl_card.pack(fill="x", pady=(8, 0))
        self.exp_tree = self._make_tree(
            tbl_card,
            ("group", "label", "trace", "org", "policy", "tlb", "cache_hr", "tlb_hr", "pf", "evict", "camat", "samat"),
            ("Experiment", "Configuration", "Trace", "Org", "Policy", "TLB", "Cache Hit%", "TLB Hit%", "PF", "Evict", "Cache AMAT", "Sys AMAT"),
            (115, 145, 130, 125, 65, 55, 85, 80, 45, 55, 90, 90),
            height=6,
        )

    def _make_tree(
        self,
        parent: tk.Widget,
        cols: tuple[str, ...],
        headings: tuple[str, ...],
        widths: tuple[int, ...],
        height: int = 10,
    ) -> ttk.Treeview:
        wrap = tk.Frame(parent, bg=BG_CARD)
        wrap.pack(fill="both", expand=True, padx=6, pady=6)

        tree = ttk.Treeview(wrap, columns=cols, show="headings", height=height)
        vsb = ttk.Scrollbar(wrap, orient="vertical", command=tree.yview)
        tree.configure(yscrollcommand=vsb.set)
        tree.pack(side="left", fill="both", expand=True)
        vsb.pack(side="right", fill="y")

        for col, head, w in zip(cols, headings, widths):
            tree.heading(col, text=head)
            tree.column(col, width=w, anchor="center", stretch=True)

        tree.tag_configure("hit", foreground=C_EMERALD)
        tree.tag_configure("miss", foreground=C_AMBER)
        tree.tag_configure("fault", foreground=C_ROSE)
        tree.tag_configure("dim", foreground="#64748B")
        tree.tag_configure("dirty", foreground=C_AMBER)
        tree.tag_configure("alt", background=BG_ROW_ALT)
        return tree

    def _build_status_bar(self) -> None:
        bar = tk.Frame(self, bg=BG_ELEV, height=26)
        bar.pack(fill="x", side="bottom")
        bar.pack_propagate(False)
        self.status_var = tk.StringVar(value="Ready.")
        tk.Label(bar, textvariable=self.status_var, bg=BG_ELEV, fg=TEXT_MUTED, font=("Segoe UI", 9), anchor="w").pack(
            side="left", padx=14
        )
        self.jar_status_var = tk.StringVar()
        tk.Label(bar, textvariable=self.jar_status_var, bg=BG_ELEV, fg=TEXT_MUTED, font=("Segoe UI", 9), anchor="e").pack(
            side="right", padx=14
        )
        self._update_jar_status()

    def _update_jar_status(self) -> None:
        if self.rars_jar_path and self.rars_jar_path.exists():
            self.jar_status_var.set(f"RARS: {self.rars_jar_path.name}")
        else:
            self.jar_status_var.set("RARS .jar not auto-detected (click 'Set RARS .jar' for live runs)")

    # ------------------------------------------------------------------
    # Data Loading & UI Population
    # ------------------------------------------------------------------
    def refresh_all_data(self, target_dir: Path) -> None:
        self.experiments = load_experiments_manifest(EXPERIMENTS_DIR)
        self._populate_dataset_combo(target_dir)
        self._load_directory(target_dir)
        self._populate_experiments_table()
        self._render_chart()

    def _populate_dataset_combo(self, active_dir: Path) -> None:
        items = ["Current Run (visualizer/results)"]
        for exp in self.experiments:
            items.append(f"{exp['group']} — {exp['label']} [{exp['id']}]")
        self.dataset_combo["values"] = items

        if active_dir.resolve() == RESULTS_DIR.resolve():
            self.dataset_combo.current(0)
        else:
            matched = 0
            for idx, exp in enumerate(self.experiments, start=1):
                if exp["dir"].resolve() == active_dir.resolve():
                    matched = idx
                    break
            self.dataset_combo.current(matched)

    def _load_directory(self, folder: Path) -> None:
        try:
            self.sim = load_simulation_dir(folder)
        except Exception as exc:
            self.status_var.set(f"Error: {exc}")
            messagebox.showwarning("Result Files Not Ready", str(exc))
            return

        self._stop_play()
        self.current_event_idx = 0
        self._update_kpis()
        self._update_config_strip()
        self._populate_hardware_tables()
        self._populate_events_table()
        self._draw_pipeline()
        self.status_var.set(f"Loaded RARS outputs from: {folder}")

    def _update_kpis(self) -> None:
        if not self.sim:
            return
        s = self.sim
        tot = s.get_int("total_requests")
        reads = s.get_int("reads")
        writes = s.get_int("writes")
        ch = s.get_int("cache_hits")
        ca = s.get_int("cache_accesses")
        chr_val = s.get_float("cache_hit_rate")
        th = s.get_int("tlb_hits")
        ta = s.get_int("tlb_accesses")
        thr_val = s.get_float("tlb_hit_rate")
        tlb_en = s.get_int("tlb_enabled", 1)
        pf = s.get_int("page_faults")
        pfr = s.get_float("page_fault_rate")
        camat = s.get_float("cache_amat_cycles")
        samat = s.get_float("system_amat_cycles")

        # 0: Total requests
        self.kpi_cards[0][0].config(text=str(tot))
        self.kpi_cards[0][1].config(text=f"{reads} Reads  |  {writes} Writes")

        # 1: Cache hit rate
        c_color = C_EMERALD if chr_val >= 65 else (C_AMBER if chr_val >= 35 else C_ROSE)
        self.kpi_cards[1][0].config(text=f"{chr_val:.2f}%", fg=c_color)
        self.kpi_cards[1][1].config(text=f"{ch} Hits / {ca} Accesses  ({s.get_int('evictions')} evict)")

        # 2: TLB hit rate
        if tlb_en == 0:
            self.kpi_cards[2][0].config(text="BYPASS", fg=TEXT_MUTED)
            self.kpi_cards[2][1].config(text=f"TLB Disabled ({s.get_int('pt_walks')} PT walks)")
        else:
            t_color = C_EMERALD if thr_val >= 70 else (C_AMBER if thr_val >= 30 else C_ROSE)
            self.kpi_cards[2][0].config(text=f"{thr_val:.2f}%", fg=t_color)
            self.kpi_cards[2][1].config(text=f"{th} Hits / {ta} Accesses")

        # 3: Page faults
        pf_color = C_EMERALD if pf == 0 else C_ROSE
        self.kpi_cards[3][0].config(text=str(pf), fg=pf_color)
        self.kpi_cards[3][1].config(text=f"PF Rate: {pfr:.2f}%  ({s.get_int('pt_walks')} walks)")

        # 4 & 5: AMAT
        self.kpi_cards[4][0].config(text=f"{camat:.2f} cyc")
        self.kpi_cards[4][1].config(text=f"1c hit + 20c miss ({s.get_float('cache_miss_rate'):.1f}%)")

        self.kpi_cards[5][0].config(text=f"{samat:.2f} cyc")
        self.kpi_cards[5][1].config(text="Cache + PT (10c) + PF (100c)")

    def _update_config_strip(self) -> None:
        if not self.sim:
            return
        s = self.sim
        tlb_txt = f"On ({s.get_int('tlb_size')} entries)" if s.get_int("tlb_enabled", 1) else "Off"
        txt = (
            f"Trace: {s.trace_label}  |  "
            f"Org: {s.get_str('cache_org')}  |  "
            f"Cap: {s.get_int('cache_capacity_bytes')}B ({s.get_int('cache_lines')}x{s.get_int('block_size')}B)  |  "
            f"Geo: {s.get_int('cache_sets')} sets x {s.get_int('cache_ways')} ways  |  "
            f"Repl: {s.get_str('repl_policy')}  |  "
            f"TLB: {tlb_txt}"
        )
        self.cfg_strip_lbl.config(text=txt)

    def _populate_hardware_tables(self) -> None:
        if not self.sim:
            return
        for tree in (self.cache_tree, self.tlb_tree, self.pt_tree):
            tree.delete(*tree.get_children())

        valid_cache = 0
        for row in self.sim.cache_rows:
            v = int(row.get("valid", "0"))
            d = int(row.get("dirty", "0"))
            if v:
                valid_cache += 1
            tag = "dim" if v == 0 else ("dirty" if d == 1 else "hit")
            self.cache_tree.insert(
                "",
                "end",
                values=(
                    row.get("index", ""),
                    row.get("way", ""),
                    v,
                    row.get("tag_or_vpn", "") if v else "-",
                    row.get("block_or_pfn", "") if v else "-",
                    d,
                    row.get("repl_seq", "") if v else "-",
                    row.get("last_used_seq", "") if v else "-",
                ),
                tags=(tag,),
            )
        self.cache_occ_lbl.config(text=f"{valid_cache} / {len(self.sim.cache_rows)} lines valid")

        valid_tlb = 0
        for row in self.sim.tlb_rows:
            v = int(row.get("valid", "0"))
            if v:
                valid_tlb += 1
            tag = "hit" if v else "dim"
            self.tlb_tree.insert(
                "",
                "end",
                values=(
                    row.get("index", ""),
                    v,
                    row.get("tag_or_vpn", "") if v else "-",
                    row.get("block_or_pfn", "") if v else "-",
                    row.get("repl_seq", "") if v else "-",
                ),
                tags=(tag,),
            )
        self.tlb_occ_lbl.config(text=f"{valid_tlb} / {len(self.sim.tlb_rows)} entries valid")

        valid_pt = 0
        for row in self.sim.page_table_rows:
            v = int(row.get("valid", "0"))
            if v:
                valid_pt += 1
            tag = "hit" if v else "dim"
            self.pt_tree.insert(
                "",
                "end",
                values=(
                    row.get("index", ""),
                    v,
                    row.get("tag_or_vpn", "") if v else "-",
                    row.get("block_or_pfn", "") if v else "-",
                    row.get("repl_seq", "") if v else "-",
                ),
                tags=(tag,),
            )
        self.pt_occ_lbl.config(text=f"{valid_pt} / {len(self.sim.page_table_rows)} pages mapped")

    def _populate_events_table(self) -> None:
        if not self.sim:
            return
        self.events_tree.delete(*self.events_tree.get_children())

        filt = self.ev_filter_var.get()
        query = self.ev_search_var.get().strip().lower()

        for ev in self.sim.events:
            if filt == "Cache Misses Only" and ev.get("cache_result") != "MISS":
                continue
            if filt == "TLB Misses Only" and ev.get("tlb_result") != "MISS":
                continue
            if filt == "Page Faults Only" and ev.get("page_fault") != "1":
                continue
            if filt == "Writes Only" and ev.get("operation") != "W":
                continue
            if filt == "Evictions Only" and ev.get("eviction") != "1":
                continue

            if query:
                hay = f"{ev.get('request','')} {ev.get('virtual_address','')} {ev.get('physical_address','')}".lower()
                if query not in hay:
                    continue

            if ev.get("page_fault") == "1":
                tag = "fault"
            elif ev.get("cache_result") == "MISS":
                tag = "miss"
            else:
                tag = "hit"

            self.events_tree.insert(
                "",
                "end",
                values=(
                    ev.get("request", ""),
                    ev.get("operation", ""),
                    ev.get("virtual_address", ""),
                    ev.get("vpn", ""),
                    ev.get("page_offset", ""),
                    ev.get("physical_address", ""),
                    ev.get("tlb_result", ""),
                    ev.get("page_fault", ""),
                    ev.get("cache_set", ""),
                    ev.get("cache_way", ""),
                    ev.get("cache_tag", ""),
                    ev.get("cache_result", ""),
                    ev.get("eviction", ""),
                    ev.get("write_data", ""),
                ),
                tags=(tag,),
            )

    def _populate_experiments_table(self) -> None:
        self.exp_tree.delete(*self.exp_tree.get_children())
        for idx, exp in enumerate(self.experiments):
            sim: SimulationData = exp["sim"]
            tlb_s = "On" if sim.get_int("tlb_enabled", 1) else "Off"
            tag = "alt" if idx % 2 == 1 else ""
            self.exp_tree.insert(
                "",
                "end",
                values=(
                    exp["group"],
                    exp["label"],
                    sim.trace_label,
                    sim.get_str("cache_org"),
                    sim.get_str("repl_policy"),
                    tlb_s,
                    f"{sim.get_float('cache_hit_rate'):.2f}%",
                    f"{sim.get_float('tlb_hit_rate'):.2f}%",
                    sim.get_int("page_faults"),
                    sim.get_int("evictions"),
                    f"{sim.get_float('cache_amat_cycles'):.2f}",
                    f"{sim.get_float('system_amat_cycles'):.2f}",
                ),
                tags=(tag,) if tag else (),
            )

    # ------------------------------------------------------------------
    # Interactive Pipeline Canvas
    # ------------------------------------------------------------------
    def _draw_pipeline(self) -> None:
        c = self.pipe_canvas
        c.delete("all")
        w = max(c.winfo_width(), 900)
        h = max(c.winfo_height(), 230)

        if not self.sim or not self.sim.events:
            c.create_text(w / 2, h / 2, text="No event trace loaded.", fill=TEXT_MUTED, font=("Segoe UI", 11))
            self.req_counter_lbl.config(text="Req 0 / 0")
            self.bit_strip_lbl.config(text="")
            return

        idx = max(0, min(self.current_event_idx, len(self.sim.events) - 1))
        self.current_event_idx = idx
        ev = self.sim.events[idx]
        self.req_counter_lbl.config(text=f"Req {idx + 1} / {len(self.sim.events)}")

        tlb_res = ev.get("tlb_result", "MISS")
        pf = ev.get("page_fault", "0") == "1"
        c_res = ev.get("cache_result", "MISS")
        evict = ev.get("eviction", "0") == "1"
        op_txt = "WRITE" if ev.get("operation") == "W" else "READ"
        va_str = ev.get("virtual_address", "0x0000")
        pa_str = ev.get("physical_address", "0x0000")

        # Determine stage states (title, line1, line2, border_color)
        if tlb_res == "HIT":
            tlb_col = C_EMERALD
            pt_col = "#475569"
            pt_l1 = "SKIPPED"
            pt_l2 = "(TLB Hit)"
        elif tlb_res == "BYPASS":
            tlb_col = "#64748B"
            pt_col = C_ROSE if pf else C_EMERALD
            pt_l1 = "PAGE FAULT" if pf else "PT HIT"
            pt_l2 = f"Alloc PFN" if pf else "Walked PT"
        else:
            tlb_col = C_AMBER
            pt_col = C_ROSE if pf else C_EMERALD
            pt_l1 = "PAGE FAULT" if pf else "PT HIT"
            pt_l2 = "Alloc Frame" if pf else "Updated TLB"

        cache_col = C_EMERALD if c_res == "HIT" else (C_ROSE if evict else C_AMBER)
        cache_l2 = f"Set {ev.get('cache_set')} | Way {ev.get('cache_way')}" + (" (EVICT)" if evict else "")

        stages = [
            ("1. CPU Request", f"{op_txt}", f"VA {va_str}", C_BLUE),
            ("2. VA Split", f"VPN = {ev.get('vpn')}", f"Off = {ev.get('page_offset')}", C_BLUE),
            ("3. TLB Lookup", f"TLB {tlb_res}", "Fast Assoc" if tlb_res != "BYPASS" else "Disabled", tlb_col),
            ("4. Page Table", pt_l1, pt_l2, pt_col),
            ("5. Physical Addr", f"PA {pa_str}", f"Tag {ev.get('cache_tag')}", C_VIOLET),
            ("6. Cache Array", f"CACHE {c_res}", cache_l2, cache_col),
        ]

        n = len(stages)
        margin_x = 24
        gap = 22
        box_w = max(120, (w - 2 * margin_x - gap * (n - 1)) / n)
        box_h = min(138, h - 56)
        y1 = (h - box_h) / 2
        y2 = y1 + box_h

        for i, (title, l1, l2, color) in enumerate(stages):
            x1 = margin_x + i * (box_w + gap)
            x2 = x1 + box_w
            cx = (x1 + x2) / 2

            c.create_rectangle(x1, y1, x2, y2, fill=BG_CARD, outline=color, width=2.2)
            c.create_rectangle(x1, y1, x2, y1 + 28, fill=BG_ELEV, outline=color, width=1)
            c.create_text(cx, y1 + 14, text=title, fill=TEXT_MUTED, font=("Segoe UI", 9, "bold"))
            c.create_text(cx, y1 + box_h * 0.52, text=l1, fill=color, font=("Segoe UI", 11, "bold"))
            c.create_text(cx, y1 + box_h * 0.77, text=l2, fill=TEXT_MAIN, font=("Consolas", 9))

            if i < n - 1:
                ax1 = x2 + 2
                ax2 = x2 + gap - 2
                ay = (y1 + y2) / 2
                c.create_line(ax1, ay, ax2, ay, fill=C_BLUE, width=2, arrow=tk.LAST, arrowshape=(8, 10, 4))

        # Bit breakdown footer
        va_int = int(va_str, 16)
        pa_int = int(pa_str, 16)
        sets = max(1, self.sim.get_int("cache_sets", 8))
        idx_bits = int(math.log2(sets))
        blk_off = pa_int & 0xF
        pfn = pa_int >> 8
        self.bit_strip_lbl.config(
            text=(
                f"Req #{ev.get('request')} [{op_txt}]  |  "
                f"VA {va_str} [VPN {ev.get('vpn')}, Off 0x{va_int & 0xFF:02X}]  ->  "
                f"PA {pa_str} [PFN {pfn}, Off 0x{pa_int & 0xFF:02X}]  |  "
                f"Cache ({idx_bits} idx, 4 off): [Tag {ev.get('cache_tag')}, Set {ev.get('cache_set')}, BlkOff 0x{blk_off:X}]"
                + (f"  |  WData={ev.get('write_data')}" if op_txt == "WRITE" else "")
            )
        )

    # ------------------------------------------------------------------
    # Stepper & Playback
    # ------------------------------------------------------------------
    def _jump_event(self, idx: int) -> None:
        self._stop_play()
        self.current_event_idx = idx
        self._draw_pipeline()

    def _step_event(self, delta: int) -> None:
        if not self.sim or not self.sim.events:
            return
        self.current_event_idx = (self.current_event_idx + delta) % len(self.sim.events)
        self._draw_pipeline()

    def _toggle_play(self) -> None:
        if self.is_playing:
            self._stop_play()
        else:
            if not self.sim or not self.sim.events:
                return
            self.is_playing = True
            self.play_btn.config(text="Pause", bg=C_AMBER, fg="#0F172A")
            self._tick_play()

    def _stop_play(self) -> None:
        self.is_playing = False
        self.play_btn.config(text="Play", bg="#0284C7", fg="#FFFFFF")
        if self._play_job is not None:
            self.after_cancel(self._play_job)
            self._play_job = None

    def _tick_play(self) -> None:
        if not self.is_playing or not self.sim or not self.sim.events:
            return
        if self.current_event_idx >= len(self.sim.events) - 1:
            self._stop_play()
            return
        self.current_event_idx += 1
        self._draw_pipeline()
        self._play_job = self.after(750, self._tick_play)

    # ------------------------------------------------------------------
    # Charts
    # ------------------------------------------------------------------
    def _render_chart(self) -> None:
        for child in self.chart_host.winfo_children():
            child.destroy()
        fig = build_figure(self.chart_view_var.get(), self.experiments, figsize=(10.5, 4.2))
        canvas = FigureCanvasTkAgg(fig, master=self.chart_host)
        canvas.draw()
        canvas.get_tk_widget().pack(fill="both", expand=True)
        self._chart_canvas = canvas

    def _on_export_charts(self) -> None:
        if not self.experiments:
            messagebox.showinfo("No Experiments", "No Phase 15 experiments found to plot.")
            return
        out_dir = RESULTS_DIR / "charts"
        paths = export_all_charts(self.experiments, out_dir)
        self.status_var.set(f"Exported {len(paths)} charts to {out_dir}")
        messagebox.showinfo("Charts Exported", f"Saved {len(paths)} PNG charts to:\n{out_dir}")

    # ------------------------------------------------------------------
    # User Actions (Dataset Selection, RARS Live Run)
    # ------------------------------------------------------------------
    def _on_dataset_selected(self, _event: Any) -> None:
        idx = self.dataset_combo.current()
        if idx <= 0:
            self._load_directory(RESULTS_DIR)
        elif idx - 1 < len(self.experiments):
            self._load_directory(self.experiments[idx - 1]["dir"])

    def _on_browse_folder(self) -> None:
        chosen = filedialog.askdirectory(initialdir=str(RESULTS_DIR), title="Select Folder with RARS CSV Outputs")
        if chosen:
            self._load_directory(Path(chosen))

    def _on_select_jar(self) -> None:
        chosen = filedialog.askopenfilename(
            title="Select RARS JAR File",
            filetypes=[("JAR files", "*.jar"), ("All files", "*.*")],
        )
        if chosen:
            self.rars_jar_path = Path(chosen)
            self._update_jar_status()

    def _on_run_rars(self) -> None:
        if not self.rars_jar_path or not self.rars_jar_path.exists():
            messagebox.showwarning(
                "RARS Not Found",
                "Select rars1_6.jar using 'Set RARS .jar' first.",
            )
            return

        trace_id = int(self.var_trace.get().split(":")[0])
        org_map = {"Direct-Mapped": 0, "2-Way Set-Associative": 1, "Fully Associative": 2}
        cache_org = org_map[self.var_org.get()]
        repl_policy = 0 if self.var_pol.get() == "FIFO" else 1
        cache_lines = int(self.var_lines.get())
        tlb_enabled = 1 if self.var_tlb.get() == "Enabled" else 0

        self.status_var.set("Running RISC-V assembly simulation in RARS...")
        self.update_idletasks()
        try:
            run_rars_simulation(
                rars_jar=self.rars_jar_path,
                trace_id=trace_id,
                cache_org=cache_org,
                repl_policy=repl_policy,
                tlb_enabled=tlb_enabled,
                cache_lines=cache_lines,
            )
        except Exception as exc:
            self.status_var.set("RARS run failed.")
            messagebox.showerror("RARS Execution Error", str(exc))
            return

        self.refresh_all_data(RESULTS_DIR)
        self.status_var.set("Live RARS simulation complete — results refreshed from RV32I output.")

    def _on_rerun_experiments(self) -> None:
        if not self.rars_jar_path or not self.rars_jar_path.exists():
            messagebox.showwarning("RARS Not Found", "Select rars1_6.jar using 'Set RARS .jar' first.")
            return
        self.status_var.set("Running all 16 Phase 15 experiments in RARS (takes ~15-20s)...")
        self.update_idletasks()
        try:
            run_all_phase15_experiments(self.rars_jar_path)
        except Exception as exc:
            messagebox.showerror("Experiment Batch Error", str(exc))
            return
        self.refresh_all_data(RESULTS_DIR)
        self.status_var.set("All 16 Phase 15 RARS experiments refreshed.")

    def _on_event_row_double_click(self, _event: Any) -> None:
        sel = self.events_tree.selection()
        if not sel:
            return
        vals = self.events_tree.item(sel[0], "values")
        if not vals:
            return
        try:
            req_num = int(vals[0]) - 1
        except ValueError:
            return
        self.notebook.select(self.tab_overview)
        self._jump_event(req_num)


def _enable_hidpi() -> None:
    try:
        ctypes.windll.shcore.SetProcessDpiAwareness(1)
    except Exception:
        pass


def main() -> None:
    _enable_hidpi()
    app = SimulatorApp()
    app.mainloop()


if __name__ == "__main__":
    main()
