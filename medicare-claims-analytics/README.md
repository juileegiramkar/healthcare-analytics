# Health Insurance Claims Analytics

**SQL · Python · DuckDB · Power BI · CMS Medicare Data**

An analysis of **5.59 million synthetic Medicare claims** (CMS DE-SynPUF, 2008–2010, 116K beneficiaries) that compares cost and service use across providers, diagnoses and regions. It also shows how the **payer (Medicare), the provider and the patient** each share the bill.

> Data note: DE-SynPUF is CMS's *synthetic* public-use file. It keeps the structure and realistic distributions of real Medicare claims but contains no real patients. 2010 claims are incomplete in the source, so year-over-year comparisons use 2008–2009.

## Power BI dashboard

`dashboard/Medicare_Claims_Analytics.pbix` has two pages:

**Cost Overview**: KPIs, spend by diagnosis, care setting, state, and monthly trend
![Cost Overview](outputs/dashboard_cost_overview.jpg)

**Cost Drivers**: chronic-condition cost curve, readmission cost, payer mix, hospital billing outliers
![Cost Drivers](outputs/dashboard_cost_drivers.jpg)

## Headline numbers

| Metric | Value |
|---|---|
| Claims analyzed | 5,587,577 (4.74M physician/carrier, 780K outpatient, 67K inpatient) |
| Beneficiaries | 116,352 (99,210 with at least one claim) |
| Total cost of care | $1.56B |
| Paid by Medicare | $1.26B (81%) |
| Paid by patients (deductibles + coinsurance) | $255M (16%) |
| Paid by other primary payers | $41M (3%) |
| Medicare spend per beneficiary with claims | $12,719 |

## Key findings

1. **Hospital stays are 1% of claims but 51% of Medicare spend.** 67K inpatient claims cost $638M, an average of about $9,500 per stay. 4.7M physician claims cost $415M combined.
2. **Chronic conditions drive cost.** Beneficiaries with 5 or more chronic conditions are **24% of the population but 59% of spend**. Average spend rises from $1,117 (no chronic conditions) to more than $37,000 (8 conditions).
3. **Heart and circulatory conditions are the top cost category** at 20% of spend ($250M). Respiratory, musculoskeletal and cancer follow.
4. **About 1 in 10 hospital stays is followed by a readmission within 30 days.** That's 6,412 readmissions costing **$63M**. Circulatory and respiratory conditions account for the most readmission cost.
5. **Spend varies about 3× by state.** Spend per beneficiary ranges from about $4K (Wyoming) to $12.9K (New Jersey), driven mostly by service volume (claims per beneficiary) rather than price.
6. **Billing outliers.** 19 of 539 hospitals (each with at least 30 stays) charge Medicare more than 2 standard deviations above the peer average per stay. They are good candidates for payment-integrity review.
7. **Patients carry a larger share of outpatient and physician costs** (22–23% vs. 10% for inpatient), which is where coinsurance burden falls.

## Recommendations

- **Care management for multi-chronic patients.** A quarter of beneficiaries drive most of the spend, so targeted care coordination for patients with 5+ conditions gives the most leverage.
- **Readmission reduction.** Discharge follow-up programs for heart failure and COPD patients target the largest pool of avoidable spend ($63M).
- **Provider benchmarking.** Review the high-cost outlier facilities against peers with the same diagnosis mix before contracting or auditing.
- **Regional utilization review.** In high-spend states the difference comes from volume, so utilization management works better there than price negotiation.

## Project structure

```
medicare-claims-analytics/
├── scripts/
│   ├── 01_download.py          # downloads CMS DE-SynPUF Sample 1
│   ├── 02_build_warehouse.py   # builds DuckDB star schema
│   └── 03_run_analysis.py      # runs SQL, exports CSVs + charts
├── sql/
│   ├── 01_build_warehouse.sql  # staging, dim_beneficiary, fact_claims, ICD-9 grouping
│   └── 02_analysis.sql         # 11 analysis queries (KPIs, payer mix, readmissions, outliers...)
├── data/processed/             # CSV outputs (Power BI sources)
├── outputs/charts/             # PNG charts
└── dashboard/                  # Power BI file + build guide
```

**Data model:** `fact_claims` (one row per claim across inpatient, outpatient and carrier, with a Medicare / other-payer / patient payment split) joined to `dim_beneficiary` (demographics, state, 11 chronic-condition flags) and `dim_state`.

## How to run

```bash
pip install duckdb pandas matplotlib requests
python scripts/01_download.py        # ~350 MB download, ~2.7 GB extracted
python scripts/02_build_warehouse.py # ~20 s
python scripts/03_run_analysis.py
```

## Ideas to extend

- Add ICD-9 code descriptions and DRG names for code-level drill-down
- Load all 20 DE-SynPUF samples (~2.3M beneficiaries)
- Predict high-cost patients next year from this year's conditions (logistic regression or gradient boosting)
- Add Part D prescription drug events
