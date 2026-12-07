"""Build the DuckDB warehouse from raw DE-SynPUF CSVs using sql/01_build_warehouse.sql."""
from pathlib import Path
import time
import duckdb

ROOT = Path(__file__).resolve().parents[1]
RAW = (ROOT / "data" / "raw").as_posix()
DB = ROOT / "data" / "medicare.duckdb"


def line_sum(prefix: str) -> str:
    """Carrier claims store up to 13 line items in wide columns; sum them into one claim amount."""
    return " + ".join(f"COALESCE(TRY_CAST({prefix}_{i} AS DOUBLE),0)" for i in range(1, 14))


def main() -> None:
    sql = (ROOT / "sql" / "01_build_warehouse.sql").read_text()
    sql = (sql.replace("{RAW}", RAW)
              .replace("{CARRIER_MEDICARE}", line_sum("LINE_NCH_PMT_AMT"))
              .replace("{CARRIER_PRIMARY}", line_sum("LINE_BENE_PRMRY_PYR_PD_AMT"))
              .replace("{CARRIER_BENE}", f"{line_sum('LINE_BENE_PTB_DDCTBL_AMT')} + {line_sum('LINE_COINSRNC_AMT')}"))
    t = time.time()
    con = duckdb.connect(str(DB))
    con.execute(sql)
    print(con.sql("""
        SELECT claim_type, count(*) AS claims, round(sum(medicare_paid)/1e6,1) AS medicare_paid_musd
        FROM fact_claims GROUP BY 1 ORDER BY 2 DESC"""))
    print(con.sql("SELECT count(*) AS beneficiaries FROM dim_beneficiary"))
    con.close()
    print(f"Built {DB.name} in {time.time() - t:.0f}s")


if __name__ == "__main__":
    main()
