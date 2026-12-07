"""Download CMS DE-SynPUF Sample 1 (synthetic Medicare claims, 2008-2010).

Source: CMS Data Entrepreneurs' Synthetic Public Use File (DE-SynPUF)
https://www.cms.gov/data-research/statistics-trends-and-reports/medicare-claims-synthetic-public-use-files
"""
from pathlib import Path
import zipfile
import requests

RAW = Path(__file__).resolve().parents[1] / "data" / "raw"
RAW.mkdir(parents=True, exist_ok=True)

CMS = "https://www.cms.gov/Research-Statistics-Data-and-Systems/Downloadable-Public-Use-Files/SynPUFs/Downloads/"
FILES = {
    "DE1_0_2008_Beneficiary_Summary_File_Sample_1.zip": CMS,
    "DE1_0_2009_Beneficiary_Summary_File_Sample_1.zip": CMS,
    "DE1_0_2008_to_2010_Inpatient_Claims_Sample_1.zip": CMS,
    "DE1_0_2008_to_2010_Outpatient_Claims_Sample_1.zip": CMS,
    "DE1_0_2008_to_2010_Carrier_Claims_Sample_1A.zip": "https://downloads.cms.gov/files/",
    "DE1_0_2008_to_2010_Carrier_Claims_Sample_1B.zip": "https://downloads.cms.gov/files/",
}


def main() -> None:
    for name, base in FILES.items():
        dest = RAW / name
        if not dest.exists():
            print(f"Downloading {name} ...", flush=True)
            with requests.get(base + name, stream=True, timeout=120) as r:
                r.raise_for_status()
                tmp = dest.with_suffix(".part")
                with open(tmp, "wb") as f:
                    for chunk in r.iter_content(1 << 20):
                        f.write(chunk)
                tmp.rename(dest)
        with zipfile.ZipFile(dest) as z:
            for member in z.namelist():
                if member.lower().endswith(".csv") and not (RAW / member).exists():
                    print(f"  extracting {member}", flush=True)
                    z.extract(member, RAW)
    print("Done.")


if __name__ == "__main__":
    main()
