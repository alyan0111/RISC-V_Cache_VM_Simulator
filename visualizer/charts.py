"""
charts.py - Matplotlib performance comparison charts for Phase 15 experiments.

All values plotted come strictly from RARS-exported summary.csv files.
"""

from __future__ import annotations

from pathlib import Path
from typing import Any

import matplotlib
from matplotlib.figure import Figure


# Dark-slate palette matching app.py
BG_DARK = "#0F172A"
BG_CARD = "#1E293B"
GRID_COLOR = "#334155"
TEXT_MAIN = "#F8FAFC"
TEXT_MUTED = "#94A3B8"
C_BLUE = "#38BDF8"
C_EMERALD = "#10B981"
C_AMBER = "#F59E0B"
C_ROSE = "#F43F5E"
C_VIOLET = "#A78BFA"


def _style_axis(ax: Any, title: str, ylabel: str = "") -> None:
    ax.set_facecolor(BG_CARD)
    ax.set_title(title, color=TEXT_MAIN, fontsize=10.5, fontweight="bold", pad=10)
    if ylabel:
        ax.set_ylabel(ylabel, color=TEXT_MUTED, fontsize=9)
    ax.tick_params(colors=TEXT_MUTED, labelsize=8.5)
    ax.grid(axis="y", color=GRID_COLOR, linestyle="--", linewidth=0.6, alpha=0.7)
    ax.set_axisbelow(True)
    for spine in ("top", "right"):
        ax.spines[spine].set_visible(False)
    for spine in ("left", "bottom"):
        ax.spines[spine].set_color(GRID_COLOR)


def _annotate_bars(ax: Any, bars: Any, fmt: str = "{:.1f}", suffix: str = "") -> None:
    for bar in bars:
        h = bar.get_height()
        ax.annotate(
            f"{fmt.format(h)}{suffix}",
            xy=(bar.get_x() + bar.get_width() / 2, h),
            xytext=(0, 4),
            textcoords="offset points",
            ha="center",
            va="bottom",
            color=TEXT_MAIN,
            fontsize=8,
            fontweight="bold",
        )


def _by_group(experiments: list[dict[str, Any]], group: str) -> list[dict[str, Any]]:
    return [e for e in experiments if e.get("group") == group]


def build_figure(view_name: str, experiments: list[dict[str, Any]], figsize: tuple[float, float] = (10.5, 5.6)) -> Figure:
    """Create a Matplotlib Figure for the selected Phase 15 comparison view."""
    fig = Figure(figsize=figsize, dpi=100, facecolor=BG_DARK)

    if not experiments:
        ax = fig.add_subplot(111)
        ax.set_facecolor(BG_CARD)
        ax.text(
            0.5,
            0.5,
            "No Phase 15 experiment data found.\nRun visualizer/rars_runner.py to generate RARS results.",
            ha="center",
            va="center",
            color=TEXT_MUTED,
            fontsize=11,
            transform=ax.transAxes,
        )
        ax.axis("off")
        return fig

    if view_name == "Executive Overview (All Experiments)":
        _plot_overview(fig, experiments)
    elif view_name == "Exp A: Cache Organization":
        _plot_exp_a(fig, _by_group(experiments, "A: Organization"))
    elif view_name == "Exp B: Replacement Policy (FIFO vs LRU)":
        _plot_exp_b(fig, _by_group(experiments, "B: Replacement"))
    elif view_name == "Exp C: TLB Impact (On vs Off)":
        _plot_exp_c(fig, _by_group(experiments, "C: TLB Impact"))
    elif view_name == "Exp D: Locality & Access Patterns":
        _plot_exp_d(fig, _by_group(experiments, "D: Locality"))
    elif view_name == "Exp E: Cache Capacity":
        _plot_exp_e(fig, _by_group(experiments, "E: Capacity"))
    else:
        _plot_overview(fig, experiments)

    fig.tight_layout(pad=2.0)
    return fig


def _plot_overview(fig: Figure, experiments: list[dict[str, Any]]) -> None:
    exp_a = _by_group(experiments, "A: Organization")
    exp_b = _by_group(experiments, "B: Replacement")
    exp_c = _by_group(experiments, "C: TLB Impact")
    exp_d = _by_group(experiments, "D: Locality")

    # 1. Organization Hit Rate
    ax1 = fig.add_subplot(2, 2, 1)
    _style_axis(ax1, "Exp A: Cache Organization (Conflict Trace)", "Cache Hit Rate (%)")
    labels_a = [e["label"] for e in exp_a]
    vals_a = [e["sim"].get_float("cache_hit_rate") for e in exp_a]
    bars = ax1.bar(labels_a, vals_a, color=[C_ROSE, C_BLUE, C_EMERALD][: len(vals_a)], width=0.52)
    ax1.set_ylim(0, 112)
    _annotate_bars(ax1, bars, "{:.1f}", "%")

    # 2. Replacement Policy
    ax2 = fig.add_subplot(2, 2, 2)
    _style_axis(ax2, "Exp B: FIFO vs LRU (2-Way Set 0)", "Cache Hit Rate (%)")
    labels_b = [e["label"] for e in exp_b]
    vals_b = [e["sim"].get_float("cache_hit_rate") for e in exp_b]
    bars = ax2.bar(labels_b, vals_b, color=[C_AMBER, C_EMERALD][: len(vals_b)], width=0.42)
    ax2.set_ylim(0, 112)
    _annotate_bars(ax2, bars, "{:.1f}", "%")

    # 3. TLB System AMAT
    ax3 = fig.add_subplot(2, 2, 3)
    _style_axis(ax3, "Exp C: TLB Impact on System AMAT", "System AMAT (cycles)")
    labels_c = [e["label"].replace(" (", "\n(") for e in exp_c]
    vals_c = [e["sim"].get_float("system_amat_cycles") for e in exp_c]
    colors_c = [C_ROSE if "Disabled" in e["label"] else C_EMERALD for e in exp_c]
    bars = ax3.bar(labels_c, vals_c, color=colors_c, width=0.5)
    ax3.set_ylim(0, max(vals_c + [10]) * 1.22)
    _annotate_bars(ax3, bars, "{:.2f}", "")

    # 4. Locality Hit Rate
    ax4 = fig.add_subplot(2, 2, 4)
    _style_axis(ax4, "Exp D: Locality Patterns (2-Way LRU)", "Cache Hit Rate (%)")
    labels_d = [e["label"] for e in exp_d]
    vals_d = [e["sim"].get_float("cache_hit_rate") for e in exp_d]
    bars = ax4.bar(labels_d, vals_d, color=[C_BLUE, C_EMERALD, C_AMBER, C_VIOLET][: len(vals_d)], width=0.52)
    ax4.set_ylim(0, 112)
    _annotate_bars(ax4, bars, "{:.1f}", "%")


def _plot_exp_a(fig: Figure, rows: list[dict[str, Any]]) -> None:
    labels = [e["label"] for e in rows]
    hits = [e["sim"].get_float("cache_hit_rate") for e in rows]
    misses = [e["sim"].get_float("cache_miss_rate") for e in rows]
    amat = [e["sim"].get_float("cache_amat_cycles") for e in rows]

    ax1 = fig.add_subplot(1, 2, 1)
    _style_axis(ax1, "Cache Hit vs Miss Rate by Organization (128B)", "Rate (%)")
    x = list(range(len(labels)))
    w = 0.34
    b1 = ax1.bar([i - w / 2 for i in x], hits, width=w, color=C_EMERALD, label="Hit Rate")
    b2 = ax1.bar([i + w / 2 for i in x], misses, width=w, color=C_ROSE, label="Miss Rate")
    ax1.set_xticks(x)
    ax1.set_xticklabels(labels)
    ax1.set_ylim(0, 115)
    ax1.legend(facecolor=BG_CARD, edgecolor=GRID_COLOR, labelcolor=TEXT_MAIN, fontsize=8.5)
    _annotate_bars(ax1, b1, "{:.1f}", "%")
    _annotate_bars(ax1, b2, "{:.1f}", "%")

    ax2 = fig.add_subplot(1, 2, 2)
    _style_axis(ax2, "Estimated Cache AMAT (Lower is Better)", "Cycles")
    b3 = ax2.bar(labels, amat, width=0.45, color=[C_ROSE, C_BLUE, C_EMERALD][: len(amat)])
    ax2.set_ylim(0, max(amat + [5]) * 1.25)
    _annotate_bars(ax2, b3, "{:.2f}", " cyc")


def _plot_exp_b(fig: Figure, rows: list[dict[str, Any]]) -> None:
    labels = [e["label"] for e in rows]
    hits = [e["sim"].get_float("cache_hit_rate") for e in rows]
    evicts = [e["sim"].get_int("evictions") for e in rows]

    ax1 = fig.add_subplot(1, 2, 1)
    _style_axis(ax1, "Replacement Policy: Cache Hit Rate (2-Way Set 0)", "Hit Rate (%)")
    b1 = ax1.bar(labels, hits, width=0.42, color=[C_AMBER, C_EMERALD][: len(hits)])
    ax1.set_ylim(0, 115)
    _annotate_bars(ax1, b1, "{:.1f}", "%")

    ax2 = fig.add_subplot(1, 2, 2)
    _style_axis(ax2, "Cache Line Evictions", "Eviction Count")
    b2 = ax2.bar(labels, evicts, width=0.42, color=[C_ROSE, C_BLUE][: len(evicts)])
    ax2.set_ylim(0, max(evicts + [4]) * 1.25)
    _annotate_bars(ax2, b2, "{:.0f}", "")


def _plot_exp_c(fig: Figure, rows: list[dict[str, Any]]) -> None:
    labels = [e["label"].replace(" (", "\n(") for e in rows]
    amat = [e["sim"].get_float("system_amat_cycles") for e in rows]
    walks = [e["sim"].get_int("pt_walks") for e in rows]

    ax1 = fig.add_subplot(1, 2, 1)
    _style_axis(ax1, "System AMAT: TLB Disabled vs Enabled", "System AMAT (cycles)")
    colors = [C_ROSE if "Disabled" in e["label"] else C_EMERALD for e in rows]
    b1 = ax1.bar(labels, amat, width=0.48, color=colors)
    ax1.set_ylim(0, max(amat + [10]) * 1.22)
    _annotate_bars(ax1, b1, "{:.2f}", "")

    ax2 = fig.add_subplot(1, 2, 2)
    _style_axis(ax2, "Page-Table Walks Required", "Walk Count")
    b2 = ax2.bar(labels, walks, width=0.48, color=colors)
    ax2.set_ylim(0, max(walks + [5]) * 1.22)
    _annotate_bars(ax2, b2, "{:.0f}", "")


def _plot_exp_d(fig: Figure, rows: list[dict[str, Any]]) -> None:
    labels = [e["label"] for e in rows]
    cache_hr = [e["sim"].get_float("cache_hit_rate") for e in rows]
    tlb_hr = [e["sim"].get_float("tlb_hit_rate") for e in rows]
    pfs = [e["sim"].get_int("page_faults") for e in rows]

    ax1 = fig.add_subplot(1, 2, 1)
    _style_axis(ax1, "Cache & TLB Hit Rates Across Access Patterns", "Hit Rate (%)")
    x = list(range(len(labels)))
    w = 0.34
    b1 = ax1.bar([i - w / 2 for i in x], cache_hr, width=w, color=C_BLUE, label="Cache Hit %")
    b2 = ax1.bar([i + w / 2 for i in x], tlb_hr, width=w, color=C_EMERALD, label="TLB Hit %")
    ax1.set_xticks(x)
    ax1.set_xticklabels(labels)
    ax1.set_ylim(0, 115)
    ax1.legend(facecolor=BG_CARD, edgecolor=GRID_COLOR, labelcolor=TEXT_MAIN, fontsize=8.5)
    _annotate_bars(ax1, b1, "{:.1f}", "%")
    _annotate_bars(ax1, b2, "{:.1f}", "%")

    ax2 = fig.add_subplot(1, 2, 2)
    _style_axis(ax2, "Page Faults by Workload", "Page Faults")
    b3 = ax2.bar(labels, pfs, width=0.45, color=[C_BLUE, C_EMERALD, C_AMBER, C_ROSE][: len(pfs)])
    ax2.set_ylim(0, max(pfs + [3]) * 1.25)
    _annotate_bars(ax2, b3, "{:.0f}", "")


def _plot_exp_e(fig: Figure, rows: list[dict[str, Any]]) -> None:
    labels = [e["label"] for e in rows]
    hits = [e["sim"].get_float("cache_hit_rate") for e in rows]
    amat = [e["sim"].get_float("cache_amat_cycles") for e in rows]

    ax1 = fig.add_subplot(1, 2, 1)
    _style_axis(ax1, "Cache Capacity Impact on Hit Rate (Random-like)", "Cache Hit Rate (%)")
    b1 = ax1.bar(labels, hits, width=0.45, color=[C_AMBER, C_BLUE, C_EMERALD][: len(hits)])
    ax1.set_ylim(0, 115)
    _annotate_bars(ax1, b1, "{:.1f}", "%")

    ax2 = fig.add_subplot(1, 2, 2)
    _style_axis(ax2, "Cache AMAT vs Capacity", "Cache AMAT (cycles)")
    b2 = ax2.bar(labels, amat, width=0.45, color=[C_ROSE, C_AMBER, C_EMERALD][: len(amat)])
    ax2.set_ylim(0, max(amat + [5]) * 1.25)
    _annotate_bars(ax2, b2, "{:.2f}", " cyc")


def export_all_charts(experiments: list[dict[str, Any]], output_dir: str | Path) -> list[Path]:
    """Save high-DPI PNGs of all Phase 15 chart views for reports/presentations."""
    out_path = Path(output_dir)
    out_path.mkdir(parents=True, exist_ok=True)
    views = [
        ("overview_all_experiments.png", "Executive Overview (All Experiments)"),
        ("expA_cache_organization.png", "Exp A: Cache Organization"),
        ("expB_replacement_policy.png", "Exp B: Replacement Policy (FIFO vs LRU)"),
        ("expC_tlb_impact.png", "Exp C: TLB Impact (On vs Off)"),
        ("expD_locality_patterns.png", "Exp D: Locality & Access Patterns"),
        ("expE_cache_capacity.png", "Exp E: Cache Capacity"),
    ]
    saved: list[Path] = []
    for fname, view_name in views:
        fig = build_figure(view_name, experiments, figsize=(11, 5.5))
        target = out_path / fname
        fig.savefig(target, dpi=180, facecolor=BG_DARK)
        saved.append(target)
    return saved
