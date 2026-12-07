# Consumer Service Complaint Analysis

**Python (pandas) · Tableau · CFPB Consumer Complaint Database**

An analysis of **662,648 real consumer complaints** filed with the Consumer Financial Protection Bureau between Dec 2025 and Nov 2026, covering 3,945 companies. It finds where service delivery breaks down most (slow resolution, poor communication, billing errors) and how well companies respond.

> Scope note: Credit-reporting disputes (91% of all CFPB volume, mostly bulk-filed) are excluded so the analysis focuses on service interactions across 10 other product lines. Complaints from the last 1–2 months may still be in progress.

## Approach
1. **Collect.** Pull 12 months of complaints from the public CFPB API, month by month, with retry and backoff.
2. **Clean.** Standardize columns, parse dates, compute days from receipt to forwarding, and flag timely response, relief outcome and vulnerable groups (Older Americans, servicemembers).
3. **Categorize.** Map CFPB's 80+ "issue" labels into **8 plain-language service-failure themes**, with keyword rules as a fallback for rare issues.
4. **Measure.** Compute volume, timeliness and relief rates by theme, product, company, channel and month.
5. **Communicate.** Summarize findings for non-technical readers, then build a Tableau dashboard and static charts.

## Key findings

| Metric | Value |
|---|---|
| Complaints answered on time | 96.3% |
| Closed with **explanation only** (no fix) | **74.9%** |
| Consumer got monetary or non-monetary relief | 19.3% |
| Untimely or still unresolved | 5.9% |
| Companies declining to give a public response | 24.0% |

1. **Most complaints get an explanation, not a fix.** Three out of four are closed with only an explanation, and fewer than 1 in 5 consumers get any relief.
2. **Billing errors are the biggest pain point** at 32% of complaints. "Attempts to collect debt not owed" alone accounts for 144K. Account access and management problems (17%) and poor communication and disclosure (16%) follow.
3. **"Slow or failed resolution" complaints get the worst outcomes.** They have the lowest relief rate of any major theme (8.4%) and the lowest timeliness (90.3%). When a company's own process is the problem, escalation rarely fixes it.
4. **Consumers in financial hardship get almost no help.** Only 3.9% of hardship complaints (struggling to pay a mortgage or loan) end in relief.
5. **Student loans are the weakest product for service.** Only 67.6% of complaints get a timely response and 1.6% get relief. Federal student-aid servicers answered 0% on time, and MOHELA answered 35% on time across 7,838 complaints.
6. **Communication is the core failure in debt collection.** Written debt notices, false statements and communication tactics account for 100K+ complaints.
7. **Channel matters.** Complaints sent by postal mail take about 6 days to reach the company, compared with 2 days for web submissions.

## Recommendations
- **Resolve, don't just explain.** Track "relief or root-cause fix" as a KPI alongside timeliness. Companies hit 96% timeliness while 75% of complaints close with explanation only.
- **Proactive status updates.** For investigations and payment-processing issues, send updates at fixed intervals (e.g. 5 and 15 days) so consumers aren't left waiting without information.
- **Plain-language debt notices.** Simplify debt validation notices and add a direct dispute link to cut communication complaints in debt collection.
- **Hardship pathways.** Give struggling borrowers a dedicated escalation path with defined options (forbearance, payment plans), since today almost none get relief.
- **Escalate chronic offenders.** Use the company scorecard to flag companies under 80% timeliness for regulatory or partner follow-up.

## Project structure
```
cfpb-complaint-analysis/
├── scripts/
│   ├── 01_download.py   # CFPB API pull (resumable, rate-limit aware)
│   └── 02_analyze.py    # cleaning, theme mapping, metrics, charts, Tableau export
├── data/processed/      # summary CSVs + tableau_complaints.csv
├── outputs/charts/      # PNG charts
└── dashboard/           # Tableau build guide
```

## How to run
```bash
pip install pandas matplotlib requests
python scripts/01_download.py   # ~10-20 min (API rate limits)
python scripts/02_analyze.py
```

## Ideas to extend
- NLP on consumer narratives (topic modeling or LLM classification) to find failures the issue labels miss
- Benchmark each company's complaints against its customer base size
- Model the probability of relief by product, issue and company
