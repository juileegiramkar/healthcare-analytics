# Power BI Dashboard: Build Guide (~35 min)

All source files are in `..\data\processed\`.

## 1. Load data (5 min)
**Home → Get data → Text/CSV**, and load each of these files (click **Load**, not Transform):

| File | Used for |
|---|---|
| `pbi_claims_summary.csv` | main fact table (672K rows) |
| `pbi_beneficiaries.csv` | beneficiary dimension |
| `chronic_condition_cost.csv` | chronic-condition chart |
| `readmissions.csv` | readmission chart |
| `provider_outliers.csv` | provider table |
| `payer_mix.csv` | payer split |

No relationships are needed. Each visual uses a single table.

## 2. Measures (5 min)
Select `pbi_claims_summary` → **New measure** for each:

```DAX
Total Claims = SUM(pbi_claims_summary[claims])
Medicare Paid = SUM(pbi_claims_summary[medicare_paid])
Patient Paid = SUM(pbi_claims_summary[beneficiary_paid])
Other Payer Paid = SUM(pbi_claims_summary[other_payer_paid])
Total Cost = [Medicare Paid] + [Patient Paid] + [Other Payer Paid]
Patient Share % = DIVIDE([Patient Paid], [Total Cost])
Avg Paid per Claim = DIVIDE([Medicare Paid], [Total Claims])
```
Format `Patient Share %` as a percentage, and the paid measures as currency with 0 decimals.

## 3. Page 1: "Cost Overview"
| Visual | Fields |
|---|---|
| 4 × **Card** (top row) | Total Claims · Medicare Paid · Patient Paid · Patient Share % |
| **Clustered bar** | Y: `dx_category` · X: Medicare Paid. Sort descending. Title: *Spend by diagnosis group* |
| **Donut** | Legend: `claim_type` · Values: Medicare Paid. Title: *Spend by setting* |
| **Filled map** (or **Map**) | Location: `state_name` · Color saturation / bubble size: Medicare Paid |
| **Line chart** | X: `claim_month` · Y: Medicare Paid · Legend: `claim_type` |
| **Slicers** (right side) | `claim_year`, `age_band`, `sex` |

## 4. Page 2: "Cost Drivers"
| Visual | Fields |
|---|---|
| **Column chart** | `chronic_condition_cost`: X `chronic_condition_count`, Y `avg_paid_per_beneficiary`. Title: *Spend rises with each chronic condition* |
| **Clustered bar** | `readmissions`: Y `dx_category`, X `readmit_cost`; add `readmit_rate_pct` to tooltips. Title: *30-day readmission cost ($63M)* |
| **100% stacked bar** | `payer_mix`: Y `claim_type`, X `medicare_paid`, `other_payer_paid`, `beneficiary_paid`. Title: *Who pays* |
| **Table** | `provider_outliers`: provider_id, stays, avg_paid_per_stay, avg_length_of_stay, cost_z_score, outlier_flag. Add a filter `outlier_flag` = High-cost outlier. Title: *High-cost hospitals* |

## 5. Finish (5 min)
- **View → Themes**: pick one clean theme (e.g. "Executive") and use it on both pages.
- Add a text box on each page with a one-line takeaway, e.g. *"24% of patients (5+ chronic conditions) drive 59% of spend."*
- **File → Save as** `dashboard\Medicare_Claims_Analytics.pbix`.
- Export screenshots of both pages to `outputs\` for the README and resume.
