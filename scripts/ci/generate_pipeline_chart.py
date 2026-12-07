#!/usr/bin/env python3
"""Generate an XmR (Individuals and Moving Range) control chart for SPARC CI.

Reads pipeline metrics from docs/ci/pipeline-metrics.csv and produces a
three-panel XmR control chart PNG at docs/ci/pipeline-performance.png.

Tracks ALL customer-facing workflows (CI, Security Scanning, CodeQL,
Compliance Check, PR Checklist) to reflect the full developer wait time.

Panel layout (matches sparc-iac reference):
  1. Individuals (X) chart — total pipeline durations with mean, UCL, LCL
  2. Moving Range (mR) chart — consecutive differences with UCL, mean
  3. Before/After bar chart — per-workflow duration comparison pre/post optimization
"""

import csv
import os
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import matplotlib.dates as mdates
import numpy as np
from datetime import datetime


# --- Paths (relative to repo root) -------------------------------------------

REPO_ROOT = Path(__file__).resolve().parents[2]
CSV_PATH = REPO_ROOT / "docs" / "ci" / "pipeline-metrics.csv"
OUTPUT_PATH = REPO_ROOT / "docs" / "ci" / "pipeline-performance.png"

# --- Theme -------------------------------------------------------------------

GRID_COLOR = "#cccccc"
PRE_COLOR = "#e74c3c"       # red — before optimization
POST_COLOR = "#2ecc71"      # green — after optimization
MEAN_COLOR = "#999999"
UCL_COLOR = "#e74c3c"
OPT_LINE_COLOR = "#3498db"  # blue dashed — optimization deployed marker

TRACKED_JOBS = [
    "security_scanning",
    "ci",
    "codeql",
    "compliance_check",
    "pr_checklist",
]


# --- Helpers ------------------------------------------------------------------

def read_metrics(path: Path):
    """Parse the CSV and return structured data grouped by commit SHA.

    Each commit triggers multiple workflows (CI, Security Scanning, etc.).
    We group by (sha, date) so each entry represents a single commit's full
    pipeline experience — total = longest workflow (the bottleneck).

    Returns:
        runs: list of dicts with keys: date, datetime, sha, jobs (dict of
              workflow_name -> duration), total (max workflow duration)
    """
    # Group by (sha, date) since each commit spawns multiple workflow run_ids
    sha_data = {}  # (sha, date) -> {jobs: {name: dur}, min_run_id}
    try:
        with open(path, newline="") as fh:
            reader = csv.DictReader(fh)
            for row in reader:
                try:
                    run_id = int(row["run_id"])
                    duration = float(row["duration_seconds"])
                    job_name = row.get("job_name", "unknown")
                    date_str = row.get("date", "")
                    sha = row.get("sha", "")
                except (ValueError, KeyError, TypeError):
                    continue

                key = (sha, date_str)
                if key not in sha_data:
                    sha_data[key] = {
                        "date": date_str,
                        "sha": sha,
                        "jobs": {},
                        "min_run_id": run_id,
                    }
                # Each workflow name maps to its duration; if duplicates, keep max
                prev = sha_data[key]["jobs"].get(job_name, 0)
                sha_data[key]["jobs"][job_name] = max(prev, duration)
                sha_data[key]["min_run_id"] = min(sha_data[key]["min_run_id"], run_id)
    except FileNotFoundError:
        return []

    if not sha_data:
        return []

    # Sort by min_run_id (chronological), take last 100 commits
    sorted_keys = sorted(sha_data.keys(), key=lambda k: sha_data[k]["min_run_id"])
    last_100 = sorted_keys[-100:]

    runs = []
    for key in last_100:
        entry = sha_data[key]
        try:
            dt = datetime.strptime(entry["date"], "%Y-%m-%d")
        except (ValueError, TypeError):
            dt = None
        # Total = max across all workflows (the bottleneck the dev waits on)
        total = max(entry["jobs"].values()) if entry["jobs"] else 0
        runs.append({
            "date": entry["date"],
            "datetime": dt,
            "sha": entry["sha"],
            "jobs": entry["jobs"],
            "total": total,
        })
    return runs


def find_optimization_index(runs):
    """Find the index of the optimization commit (via OPTIMIZATION_SHA env var).

    Returns index into runs list, or None.
    """
    opt_sha = os.environ.get("OPTIMIZATION_SHA", "")
    if not opt_sha:
        return None
    for i, run in enumerate(runs):
        if run["sha"] == opt_sha:
            return i
    return None


def compute_xmr(values):
    """Compute XmR chart statistics.

    Returns:
        mr: moving range values (len = n, first is NaN)
        x_bar: mean of individuals
        mr_bar: mean of moving ranges
        ucl_x: UCL for individuals (x_bar + 2.66 * mr_bar)
        lcl_x: LCL for individuals (x_bar - 2.66 * mr_bar, floor 0)
        ucl_mr: UCL for moving range (3.267 * mr_bar)
    """
    vals = np.array(values, dtype=float)
    diffs = np.abs(np.diff(vals))
    x_bar = float(np.mean(vals))
    mr_bar = float(np.mean(diffs)) if len(diffs) > 0 else 0.0

    ucl_x = x_bar + 2.66 * mr_bar
    lcl_x = max(0.0, x_bar - 2.66 * mr_bar)
    ucl_mr = 3.267 * mr_bar  # D4 = 3.267 for n=2

    mr = [float("nan")] + diffs.tolist()
    return mr, x_bar, mr_bar, ucl_x, lcl_x, ucl_mr


def to_minutes(seconds):
    """Convert seconds to minutes."""
    return seconds / 60.0


def generate_placeholder(output_path: Path):
    """Generate a placeholder chart when insufficient data is available."""
    fig, axes = plt.subplots(3, 1, figsize=(14, 10), gridspec_kw={"height_ratios": [3, 2, 2]})
    fig.suptitle(
        "Pipeline Performance XmR Control Chart\nSPARC CI Pipeline \u2014 Total Workflow Duration (wall-clock)",
        fontsize=14, fontweight="bold",
    )
    for ax in axes:
        ax.text(
            0.5, 0.5,
            "Collecting data\u2026\nXmR chart will render after 2+ pipeline runs.",
            transform=ax.transAxes, fontsize=16, fontweight="bold",
            color="#999999", ha="center", va="center", linespacing=1.6,
        )
        ax.set_xticks([])
        ax.set_yticks([])
    fig.tight_layout()
    fig.savefig(output_path, dpi=150)
    plt.close(fig)


def split_index(runs):
    """Index of the optimization commit when it splits the runs into a pre and
    a post series (it must not be the last run); otherwise None."""
    opt_idx = find_optimization_index(runs)
    if opt_idx is not None and opt_idx < len(runs) - 1:
        return opt_idx
    return None


def nan_mean(values):
    """Mean of the non-NaN values, or 0 when there are none."""
    clean = [v for v in values if not np.isnan(v)]
    return float(np.mean(clean)) if clean else 0


def style_panel(ax, ylabel, title):
    """Axis label, title, legend and grid shared by the X and mR panels."""
    ax.set_ylabel(ylabel, fontsize=10)
    ax.set_title(title, fontsize=11, fontweight="bold", loc="left")
    ax.legend(fontsize=8, loc="upper right")
    ax.grid(True, color=GRID_COLOR, linewidth=0.3, alpha=0.5)


def draw_x_limits(ax, mean, ucl, lcl):
    """Mean, UCL and (when above zero) LCL lines on the Individuals panel."""
    ax.axhline(mean, color=MEAN_COLOR, linewidth=1, linestyle="--",
               label=f"X\u0304={mean:.1f}m")
    ax.axhline(ucl, color=UCL_COLOR, linewidth=0.8, linestyle="--", alpha=0.6,
               label=f"UCL={ucl:.1f}m")
    if lcl > 0:
        ax.axhline(lcl, color=MEAN_COLOR, linewidth=0.8, linestyle="--", alpha=0.6,
                   label=f"LCL={lcl:.1f}m")


def draw_individuals(ax, x_values, totals_min, split, xbar_limits):
    """Panel 1: the Individuals (X) chart."""
    if split is not None:
        pre_x, post_x = x_values[:split + 1], x_values[split:]
        pre_y, post_y = totals_min[:split + 1], totals_min[split:]

        # Only the pre-optimization limits are drawn; the post series is plotted
        # against them, so its own limits and moving ranges are not needed here.
        _, pre_xbar, _, pre_ucl, pre_lcl, _ = compute_xmr(pre_y)
        _, post_xbar, _, _, _, _ = compute_xmr(post_y)

        ax.plot(pre_x, pre_y, "o-", color=PRE_COLOR, markersize=4, linewidth=1.2,
                label=f"Pre (n={len(pre_y)}, X\u0304={pre_xbar:.1f}m)")
        ax.plot(post_x, post_y, "o-", color=POST_COLOR, markersize=4, linewidth=1.2,
                label=f"Post (n={len(post_y)}, X\u0304={post_xbar:.1f}m)")
        draw_x_limits(ax, pre_xbar, pre_ucl, pre_lcl)
        ax.axvline(x_values[split], color=OPT_LINE_COLOR, linewidth=1.5,
                   linestyle="--", label="Optimization deployed")
    else:
        # No optimization split — single series
        x_bar, ucl_x, lcl_x = xbar_limits
        ax.plot(x_values, totals_min, "o-", color=PRE_COLOR, markersize=4,
                linewidth=1.2, label=f"n={len(totals_min)}, X\u0304={x_bar:.1f}m")
        draw_x_limits(ax, x_bar, ucl_x, lcl_x)

    style_panel(ax, "Duration (minutes)", "Individuals (X) Chart")


def draw_moving_range(ax, x_values, mr, split, mr_limits):
    """Panel 2: the Moving Range (mR) chart."""
    if split is not None:
        pre_mr_vals, post_mr_vals = mr[:split + 1], mr[split:]
        pre_mr_mean = nan_mean(pre_mr_vals)
        post_mr_mean = nan_mean(post_mr_vals)

        ax.plot(x_values[:split + 1], pre_mr_vals, "o-", color=PRE_COLOR, markersize=3,
                linewidth=1, label=f"Pre mR\u0304={pre_mr_mean:.2f}m")
        ax.plot(x_values[split:], post_mr_vals, "o-", color=POST_COLOR, markersize=3,
                linewidth=1, label=f"Post mR\u0304={post_mr_mean:.2f}m")
        ax.axhline(pre_mr_mean, color=MEAN_COLOR, linewidth=0.8, linestyle="--")
        ax.axhline(3.267 * pre_mr_mean, color=UCL_COLOR, linewidth=0.8,
                   linestyle="--", alpha=0.6, label=f"UCL={3.267 * pre_mr_mean:.1f}m")
        ax.axvline(x_values[split], color=OPT_LINE_COLOR, linewidth=1.5, linestyle="--")
    else:
        mr_bar, ucl_mr = mr_limits
        ax.plot(x_values, mr, "o-", color=PRE_COLOR, markersize=3, linewidth=1,
                label=f"mR\u0304={mr_bar:.2f}m")
        ax.axhline(mr_bar, color=MEAN_COLOR, linewidth=0.8, linestyle="--")
        ax.axhline(ucl_mr, color=UCL_COLOR, linewidth=0.8, linestyle="--", alpha=0.6,
                   label=f"UCL={ucl_mr:.1f}m")

    style_panel(ax, "Moving Range (min)", "Moving Range (mR) Chart")


def job_averages(pre_runs, post_runs):
    """Average per-job duration in minutes, before and after, for each tracked
    job that has data on either side."""
    job_names, pre_avgs, post_avgs = [], [], []
    for job in TRACKED_JOBS:
        pre_vals = [r["jobs"].get(job, 0) for r in pre_runs if job in r["jobs"]]
        post_vals = [r["jobs"].get(job, 0) for r in post_runs if job in r["jobs"]]
        if pre_vals or post_vals:
            job_names.append(job.replace("_", " ").title())
            pre_avgs.append(to_minutes(float(np.mean(pre_vals))) if pre_vals else 0)
            post_avgs.append(to_minutes(float(np.mean(post_vals))) if post_vals else 0)
    return job_names, pre_avgs, post_avgs


def label_bars(ax, bars):
    """Write each non-zero bar's value above it."""
    for bar in bars:
        h = bar.get_height()
        if h > 0:
            ax.text(bar.get_x() + bar.get_width() / 2, h + 0.02,
                    f"{h:.1f}m", ha="center", va="bottom", fontsize=7)


def draw_job_bars(ax, runs, split):
    """Panel 3: the before/after per-workflow bar chart."""
    if split is not None:
        pre_runs, post_runs = runs[:split + 1], runs[split + 1:]
    else:
        # No split — show all runs as "pre" only
        pre_runs, post_runs = runs, []

    job_names, pre_avgs, post_avgs = job_averages(pre_runs, post_runs)
    if job_names:
        bar_x = np.arange(len(job_names))
        bar_width = 0.35

        bars_pre = ax.bar(bar_x - bar_width / 2, pre_avgs, bar_width,
                          color=PRE_COLOR, alpha=0.85, label="Before")
        bars_post = []
        if post_runs:
            bars_post = ax.bar(bar_x + bar_width / 2, post_avgs, bar_width,
                               color=POST_COLOR, alpha=0.85, label="After")
        label_bars(ax, bars_pre)
        label_bars(ax, bars_post)

        ax.set_xticks(bar_x)
        ax.set_xticklabels(job_names, rotation=30, ha="right", fontsize=8)
        ax.set_ylabel("Avg (min)", fontsize=10)
        ax.legend(fontsize=8, loc="upper right")
    else:
        ax.text(0.5, 0.5, "No per-job data available",
                transform=ax.transAxes, fontsize=14, color="#999",
                ha="center", va="center")

    ax.grid(True, axis="y", color=GRID_COLOR, linewidth=0.3, alpha=0.5)


def generate_chart(output_path: Path, runs):
    """Generate the 3-panel XmR control chart."""
    totals_min = [to_minutes(r["total"]) for r in runs]

    # Use datetime x-axis if available, otherwise sequential index
    has_dates = all(r["datetime"] is not None for r in runs)
    x_values = [r["datetime"] for r in runs] if has_dates else list(range(len(runs)))
    split = split_index(runs)

    # Compute XmR on total durations (in minutes)
    mr, x_bar, mr_bar, ucl_x, lcl_x, ucl_mr = compute_xmr(totals_min)

    fig, (ax_x, ax_mr, ax_bar) = plt.subplots(
        3, 1, figsize=(14, 10),
        gridspec_kw={"height_ratios": [3, 2, 2]},
    )
    fig.suptitle(
        "Pipeline Performance XmR Control Chart\n"
        "SPARC CI Pipeline \u2014 Total Workflow Duration (wall-clock)",
        fontsize=13, fontweight="bold",
    )

    draw_individuals(ax_x, x_values, totals_min, split, (x_bar, ucl_x, lcl_x))
    draw_moving_range(ax_mr, x_values, mr, split, (mr_bar, ucl_mr))
    draw_job_bars(ax_bar, runs, split)

    if has_dates:
        for ax in (ax_x, ax_mr):
            ax.xaxis.set_major_formatter(mdates.DateFormatter("%m/%d %H:%M"))
            ax.tick_params(axis="x", rotation=30, labelsize=8)

    fig.tight_layout()
    fig.savefig(output_path, dpi=150)
    plt.close(fig)


# --- Main ---------------------------------------------------------------------

def main():
    runs = read_metrics(CSV_PATH)

    OUTPUT_PATH.parent.mkdir(parents=True, exist_ok=True)

    if len(runs) < 2:
        generate_placeholder(OUTPUT_PATH)
        print(f"Placeholder chart written to {OUTPUT_PATH}")
    else:
        generate_chart(OUTPUT_PATH, runs)
        print(f"XmR chart written to {OUTPUT_PATH} ({len(runs)} runs)")


if __name__ == "__main__":
    main()
