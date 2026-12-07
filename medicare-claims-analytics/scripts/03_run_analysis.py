"""Run sql/02_analysis.sql, export each result to CSV, and render summary charts."""
from pathlib import Path
import re
import duckdb
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "data" / "processed"
CHARTS = ROOT / "outputs" / "charts"
OUT.mkdir(parents=True, exist_ok=True)
CHARTS.mkdir(parents=True, exist_ok=True)

BLUE, GREY = "#2b6cb0", "#a0aec0"
plt.rcParams.update({"figure.dpi": 120, "axes.spines.top": False, "axes.spines.right": False,
                     "font.size": 10})


def run_queries(con) -> dict:
    text = (ROOT / "sql" / "02_analysis.sql").read_text()
    blocks = re.split(r"^-- name: (\w+)\s*$", text, flags=re.M)[1:]
    results = {}
    for name, sql in zip(blocks[::2], blocks[1::2]):
        df = con.sql(sql).df()
        df.to_csv(OUT / f"{name}.csv", index=False)
        results[name] = df
        print(f"{name:26s} {len(df):>8,} rows")
    return results


def barh(df, label, value, title, fname, fmt="${:,.0f}", top=None, highlight=None):
    d = df.head(top) if top else df
    d = d.iloc[::-1]
    colors = [BLUE if (highlight is None or highlight(r)) else GREY for _, r in d.iterrows()]
    fig, ax = plt.subplots(figsize=(8, 0.35 * len(d) + 1.2))
    ax.barh(d[label].astype(str), d[value], color=colors)
    for i, v in enumerate(d[value]):
        ax.text(v, i, " " + fmt.format(v), va="center", fontsize=8)
    ax.set_title(title, loc="left", fontweight="bold")
    ax.xaxis.set_visible(False)
    fig.tight_layout()
    fig.savefig(CHARTS / fname)
    plt.close(fig)


def charts(r: dict) -> None:
    barh(r["cost_by_diagnosis"], "dx_category", "medicare_paid",
         "Medicare spend by primary diagnosis group", "01_spend_by_diagnosis.png", top=10)
    st = r["cost_by_state"].dropna(subset=["state_abbr"])
    barh(st, "state_name", "paid_per_beneficiary",
         "Highest Medicare spend per beneficiary (top 15 states)", "02_spend_per_bene_by_state.png", top=15)

    cc = r["chronic_condition_cost"]
    fig, ax = plt.subplots(figsize=(8, 4))
    ax.bar(cc["chronic_condition_count"], cc["avg_paid_per_beneficiary"], color=BLUE)
    ax.set_title("Average Medicare spend per beneficiary by number of chronic conditions",
                 loc="left", fontweight="bold")
    ax.set_xlabel("Chronic conditions")
    ax.yaxis.set_major_formatter(matplotlib.ticker.StrMethodFormatter("${x:,.0f}"))
    fig.tight_layout(); fig.savefig(CHARTS / "03_chronic_condition_cost.png"); plt.close(fig)

    pm = r["payer_mix"]
    fig, ax = plt.subplots(figsize=(8, 3))
    left = 0
    for col, color, lab in [("pct_medicare", BLUE, "Medicare"), ("pct_other_payer", "#ed8936", "Other payer"),
                            ("pct_beneficiary", "#48bb78", "Patient")]:
        ax.barh(pm["claim_type"], pm[col], left=left, color=color, label=lab)
        left = left + pm[col]
    ax.set_title("Who pays: share of cost by claim type (%)", loc="left", fontweight="bold")
    ax.legend(loc="lower center", bbox_to_anchor=(0.5, -0.45), ncol=3, frameon=False)
    fig.tight_layout(); fig.savefig(CHARTS / "04_payer_mix.png"); plt.close(fig)

    barh(r["readmissions"], "dx_category", "readmit_rate_pct",
         "30-day readmission rate by diagnosis group", "05_readmission_rate.png",
         fmt="{:.1f}%", top=10)


def main() -> None:
    con = duckdb.connect(str(ROOT / "data" / "medicare.duckdb"), read_only=True)
    results = run_queries(con)
    charts(results)
    con.close()
    print(f"CSVs -> {OUT}\nCharts -> {CHARTS}")


if __name__ == "__main__":
    main()
