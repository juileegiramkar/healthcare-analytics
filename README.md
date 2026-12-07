# Health Care Analytics Projects

Two end-to-end analytics projects built on public U.S. health care and consumer-service data.

| Project | Stack | Data | Highlights |
|---|---|---|---|
| [Health Insurance Claims Analytics](medicare-claims-analytics/) | SQL (DuckDB), Python, Power BI | CMS Medicare DE-SynPUF: 5.59M synthetic claims, 116K beneficiaries | Payer/provider/patient cost split, chronic-condition cost drivers, 30-day readmissions, provider billing outliers, regional variation |
| [Consumer Service Complaint Analysis](cfpb-complaint-analysis/) | Python (pandas), Tableau | CFPB Consumer Complaint Database: 12 months of real complaints | Service-failure themes, company response quality, timeliness, relief rates · [Live Tableau dashboard](https://public.tableau.com/app/profile/juilee.giramkar/viz/CFPB_Complaints_Dashboard/Wherecustomerservicebreaksdown-12monthsofCFPBcomplaintsexcl_creditreporting) |

## Setup
```bash
pip install -r requirements.txt
```
Each project folder has its own README with run steps, findings and a dashboard build guide.
