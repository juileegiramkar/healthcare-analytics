# Tableau Public Dashboard: Build Guide (~30 min)

Source file: `..\data\processed\tableau_complaints.csv` (one row per complaint).

## 1. Connect (2 min)
Open Tableau Public → **Connect → Text file** → `tableau_complaints.csv`.
Check the data types on the Data Source tab: `date_received` = Date & Time, `received_month` = Date, and `is_timely`, `got_relief`, `no_public_response` = Boolean.

## 2. Calculated fields (5 min)
**Analysis → Create Calculated Field**:

```
Complaints        = COUNTD([complaint_id])
Timely Rate       = AVG(IIF([is_timely], 1, 0))
Relief Rate       = AVG(IIF([got_relief], 1, 0))
Explanation Only  = AVG(IIF([response_category] = "Explanation only", 1, 0))
```
Right-click each rate → **Default Properties → Number Format → Percentage (1 decimal)**.

## 3. Sheets (15 min)
| Sheet name | Build |
|---|---|
| **KPI** | Text table: `Complaints`, `Timely Rate`, `Relief Rate`, `Explanation Only` on Measure Values. Make the font large. |
| **Themes** | Rows: `theme` · Columns: `Complaints` · sort descending · Color: `Relief Rate` (blue sequential) |
| **Theme × Product** | Rows: `product` · Columns: `theme` · Mark: Square · Color: `Complaints` (heatmap) · Label: `Complaints` |
| **Response** | Rows: `response_category` · Columns: `Complaints` · or a pie with Angle = `Complaints` |
| **Trend** | Columns: `received_month` (continuous month) · Rows: `Complaints` · Color: `theme` |
| **Map** | Double-click `state` → filled map · Color: `Complaints` |
| **Companies** | Rows: `company` · Columns: `Complaints`, `Timely Rate`, `Relief Rate` · Filter: Complaints ≥ 500 · sort by Timely Rate ascending · Top 15 |

## 4. Dashboard (8 min)
- **New Dashboard**, size **Automatic** (or 1400 × 900).
- Layout: KPI across the top. Below it, Themes on the left and Response on the right. Then the Theme × Product heatmap across the full width. At the bottom, Trend and Companies.
- Add filters for `product` and `received_month` and set them to **Apply to all worksheets using this data source**.
- On Themes, click the dashboard **Use as Filter** icon so clicking a theme filters everything else.
- Add a title: *"Where customer service breaks down: 12 months of CFPB complaints"*.

## 5. Save
**File → Save to Tableau Public** (you'll need to sign in). Copy the public link into the README and your resume.
