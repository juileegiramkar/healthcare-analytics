"""Download 12 months of CFPB consumer complaints via the public API.

Credit-reporting complaints (~91% of volume, largely bulk-filed disputes) are
excluded so the analysis focuses on service delivery across other products.
Source: https://www.consumerfinance.gov/data-research/consumer-complaints/
"""
from pathlib import Path
import time
import requests
import pandas as pd

RAW = Path(__file__).resolve().parents[1] / "data" / "raw"
CHUNKS = RAW / "chunks"
CHUNKS.mkdir(parents=True, exist_ok=True)

API = "https://www.consumerfinance.gov/data-research/consumer-complaints/search/api/v1/"
DATE_MIN, DATE_MAX = "2025-12-01", "2026-11-30"
PRODUCTS = [
    "Debt collection",
    "Credit card",
    "Checking or savings account",
    "Money transfer, virtual currency, or money service",
    "Mortgage",
    "Vehicle loan or lease",
    "Student loan",
    "Payday loan, title loan, personal loan, or advance loan",
    "Prepaid card",
    "Debt or credit management",
]


def main() -> None:
    # The API rejects exports over 100k rows, so pull one product-month at a time.
    months = pd.date_range(DATE_MIN, DATE_MAX, freq="MS")
    frames = []
    for product in PRODUCTS:
        n = 0
        for start in months:
            end = start + pd.offsets.MonthEnd(0)
            params = {
                "date_received_min": start.strftime("%Y-%m-%d"),
                "date_received_max": end.strftime("%Y-%m-%d"),
                "product": product,
                "format": "csv",
                "no_aggs": "true",
                "size": 100000,
            }
            chunk = CHUNKS / f"{product[:20].replace(' ', '_').replace(',', '')}_{start:%Y%m}.csv"
            if not chunk.exists():
                for attempt in range(6):
                    r = requests.get(API, params=params, timeout=600)
                    if r.status_code != 429:
                        break
                    wait = 15 * (attempt + 1)
                    print(f"  rate limited, waiting {wait}s", flush=True)
                    time.sleep(wait)
                r.raise_for_status()
                chunk.write_text(r.text, encoding="utf-8")
                time.sleep(2)
            if chunk.stat().st_size > 0:
                df = pd.read_csv(chunk, dtype=str)
                n += len(df)
                frames.append(df)
        print(f"{product}: {n:,} rows", flush=True)
    out = pd.concat(frames, ignore_index=True).drop_duplicates("Complaint ID")
    out.to_csv(RAW / "cfpb_complaints_12mo.csv", index=False)
    print(f"Saved {len(out):,} complaints.")


if __name__ == "__main__":
    main()
