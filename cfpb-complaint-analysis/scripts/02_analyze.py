"""Clean CFPB complaints, group them into service-failure themes, and export
summary tables, charts and a Tableau-ready dataset."""
from pathlib import Path
import re
import pandas as pd
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

ROOT = Path(__file__).resolve().parents[1]
RAW = ROOT / "data" / "raw" / "cfpb_complaints_12mo.csv"
OUT = ROOT / "data" / "processed"
CHARTS = ROOT / "outputs" / "charts"
OUT.mkdir(parents=True, exist_ok=True)
CHARTS.mkdir(parents=True, exist_ok=True)

# Each CFPB "Issue" is assigned to one plain-language service-failure theme.
THEMES = {
    "Billing errors & disputed charges": [
        "Attempts to collect debt not owed", "Problem with a purchase shown on your statement",
        "Problem with a lender or other company charging your account", "Incorrect information on your report",
        "Problem with a purchase or transfer", "Other transaction problem", "Wrong amount charged or received",
    ],
    "Poor communication & disclosure": [
        "Written notification about debt", "False statements or representation", "Communication tactics",
        "Electronic communications", "Advertising and marketing, including promotional offers",
        "Confusing or missing disclosures", "Threatened to contact someone or share information improperly",
        "Advertising", "Confusing or misleading advertising or marketing",
    ],
    "Slow or failed problem resolution": [
        "Problem with a company's investigation into an existing problem", "Dealing with your lender or servicer",
        "Money was not available when promised", "Trouble during payment process", "Problem when making payments",
        "Managing the loan or lease", "Problems at the end of the loan or lease", "Problem with customer service",
    ],
    "Account access & management": [
        "Managing an account", "Closing an account", "Closing your account", "Opening an account",
        "Getting a credit card", "Trouble using your card", "Trouble using the card",
        "Trouble accessing funds in your mobile or digital wallet",
        "Managing, opening, or closing your mobile wallet account",
    ],
    "Threats & aggressive collection": [
        "Took or threatened to take negative or legal action", "Repossession",
    ],
    "Unexpected fees & interest": [
        "Fees or interest", "Charged fees or interest you didn't expect", "Problem caused by your funds being low",
    ],
    "Fraud & unauthorized activity": [
        "Fraud or scam", "Unauthorized transactions or other transaction problem",
    ],
    "Financial hardship": [
        "Struggling to pay mortgage", "Struggling to repay your loan", "Struggling to pay your loan",
    ],
}
ISSUE_TO_THEME = {issue: theme for theme, issues in THEMES.items() for issue in issues}
# Fallback keyword rules for less common issues.
KEYWORDS = [
    (r"fraud|scam|unauthori|stolen|identity", "Fraud & unauthorized activity"),
    (r"fee|interest|charge", "Unexpected fees & interest"),
    (r"communicat|disclos|advertis|statement|notif|information|mislead", "Poor communication & disclosure"),
    (r"investigat|servic|payment|delay|time|waiting|resolv", "Slow or failed problem resolution"),
    (r"account|card|open|clos|access", "Account access & management"),
    (r"struggl|hardship|repay", "Financial hardship"),
]


def theme_for(issue: str) -> str:
    if issue in ISSUE_TO_THEME:
        return ISSUE_TO_THEME[issue]
    low = str(issue).lower()
    for pattern, theme in KEYWORDS:
        if re.search(pattern, low):
            return theme
    return "Other"


def clean(df: pd.DataFrame) -> pd.DataFrame:
    df = df.rename(columns=lambda c: re.sub(r"[^a-z0-9]+", "_", c.lower()).strip("_"))
    df["date_received"] = pd.to_datetime(df["date_received"], utc=True).dt.tz_localize(None)
    df["date_sent_to_company"] = pd.to_datetime(df["date_sent_to_company"], utc=True).dt.tz_localize(None)
    df["received_month"] = df["date_received"].dt.to_period("M").dt.to_timestamp()
    df["days_to_forward"] = (df["date_sent_to_company"].dt.normalize() - df["date_received"].dt.normalize()).dt.days
    df["theme"] = df["issue"].map(theme_for)
    df["is_timely"] = df["timely_response"].eq("Yes")
    resp = df["company_response_to_consumer"].fillna("")
    df["got_relief"] = resp.str.contains("relief")
    df["response_category"] = (resp
        .replace({"Closed with monetary relief": "Relief provided", "Closed with non-monetary relief": "Relief provided",
                  "Closed with explanation": "Explanation only", "Closed": "Closed (no detail)",
                  "In progress": "Still in progress", "Untimely response": "Untimely response", "": "Unknown"}))
    df["no_public_response"] = df["company_public_response"].fillna("").str.contains("chooses not to provide")
    df["is_older_american"] = df["tags"].fillna("").str.contains("Older American")
    df["is_servicemember"] = df["tags"].fillna("").str.contains("Servicemember")
    return df


def summarize(df: pd.DataFrame) -> dict:
    agg = dict(complaints=("complaint_id", "count"), timely_rate=("is_timely", "mean"),
               relief_rate=("got_relief", "mean"), avg_days_to_forward=("days_to_forward", "mean"))
    t = {}
    t["kpi_summary"] = pd.DataFrame([{
        "complaints": len(df), "companies": df["company"].nunique(),
        "timely_rate": df["is_timely"].mean(), "relief_rate": df["got_relief"].mean(),
        "explanation_only_rate": df["response_category"].eq("Explanation only").mean(),
        "no_public_response_rate": df["no_public_response"].mean(),
        "date_min": df["date_received"].min().date(), "date_max": df["date_received"].max().date()}])
    t["by_theme"] = (df.groupby("theme").agg(**agg).sort_values("complaints", ascending=False)
                       .assign(pct_of_complaints=lambda x: x.complaints / len(df)))
    t["by_product"] = df.groupby("product").agg(**agg).sort_values("complaints", ascending=False)
    t["theme_by_product"] = pd.crosstab(df["product"], df["theme"])
    t["by_response"] = df["response_category"].value_counts(normalize=True).rename("share").to_frame()
    t["by_month"] = df.groupby("received_month").agg(**agg)
    t["by_channel"] = df.groupby("submitted_via").agg(**agg).sort_values("complaints", ascending=False)
    top = df.groupby("company").agg(**agg).query("complaints >= 500")
    t["companies"] = top.sort_values("complaints", ascending=False)
    t["top_issues"] = (df.groupby(["theme", "issue"]).size().rename("complaints")
                         .sort_values(ascending=False).head(25).to_frame())
    for name, tbl in t.items():
        tbl.to_csv(OUT / f"{name}.csv", index=name not in ("kpi_summary",))
        print(f"{name:18s} {len(tbl):>6,} rows")
    return t


BLUE, GREY = "#2b6cb0", "#a0aec0"
plt.rcParams.update({"figure.dpi": 120, "axes.spines.top": False, "axes.spines.right": False, "font.size": 10})


def barh(s: pd.Series, title: str, fname: str, fmt: str = "{:,.0f}") -> None:
    s = s.iloc[::-1]
    fig, ax = plt.subplots(figsize=(8, 0.4 * len(s) + 1.2))
    ax.barh(s.index.astype(str), s.values, color=BLUE)
    for i, v in enumerate(s.values):
        ax.text(v, i, " " + fmt.format(v), va="center", fontsize=8)
    ax.set_title(title, loc="left", fontweight="bold")
    ax.xaxis.set_visible(False)
    fig.tight_layout(); fig.savefig(CHARTS / fname); plt.close(fig)


def charts(t: dict) -> None:
    barh(t["by_theme"]["complaints"], "Complaints by service-failure theme", "01_complaints_by_theme.png")
    barh(t["by_theme"]["relief_rate"] * 100, "Share of complaints where the consumer got relief (%)",
         "02_relief_rate_by_theme.png", "{:.1f}%")
    barh(t["by_response"]["share"] * 100, "How companies responded (%)", "03_company_response.png", "{:.1f}%")
    worst = t["companies"].sort_values("timely_rate").head(12)["timely_rate"] * 100
    barh(worst, "Lowest timely-response rates (companies with 500+ complaints, %)",
         "04_least_timely_companies.png", "{:.1f}%")
    m = t["by_month"]
    fig, ax = plt.subplots(figsize=(8, 3.5))
    ax.plot(m.index, m["complaints"], color=BLUE, marker="o")
    ax.set_title("Monthly complaint volume", loc="left", fontweight="bold")
    ax.yaxis.set_major_formatter(matplotlib.ticker.StrMethodFormatter("{x:,.0f}"))
    fig.autofmt_xdate(); fig.tight_layout(); fig.savefig(CHARTS / "05_monthly_volume.png"); plt.close(fig)


def main() -> None:
    df = clean(pd.read_csv(RAW, dtype=str))
    t = summarize(df)
    charts(t)
    cols = ["complaint_id", "date_received", "received_month", "product", "sub_product", "issue", "sub_issue",
            "theme", "company", "state", "submitted_via", "company_response_to_consumer", "response_category",
            "is_timely", "got_relief", "no_public_response", "days_to_forward", "is_older_american",
            "is_servicemember"]
    df[cols].to_csv(OUT / "tableau_complaints.csv", index=False)
    print(f"tableau_complaints {len(df):,} rows -> {OUT}")


if __name__ == "__main__":
    main()
