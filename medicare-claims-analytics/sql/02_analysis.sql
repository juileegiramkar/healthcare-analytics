-- Analysis queries. Each block starts with "-- name: <output_name>" and is exported to
-- data/processed/<output_name>.csv by scripts/03_run_analysis.py.

-- name: kpi_summary
-- Headline numbers for the dashboard cards.
SELECT
  count(*)                                    AS total_claims,
  count(DISTINCT bene_id)                     AS beneficiaries_with_claims,
  round(sum(medicare_paid), 0)                AS medicare_paid,
  round(sum(other_payer_paid), 0)             AS other_payer_paid,
  round(sum(beneficiary_paid), 0)             AS beneficiary_paid,
  round(sum(total_allowed), 0)                AS total_cost,
  round(sum(medicare_paid) / count(DISTINCT bene_id), 0) AS medicare_paid_per_beneficiary
FROM fact_claims;

-- name: cost_by_claim_type_year
-- Where the money goes: hospital stays vs. outpatient vs. physician claims.
SELECT claim_type, claim_year,
       count(*)                                  AS claims,
       round(sum(medicare_paid), 0)              AS medicare_paid,
       round(avg(medicare_paid), 2)              AS avg_paid_per_claim,
       round(sum(beneficiary_paid), 0)           AS beneficiary_paid
FROM fact_claims
WHERE claim_year BETWEEN 2008 AND 2010
GROUP BY ALL ORDER BY claim_type, claim_year;

-- name: payer_mix
-- How the bill is split between Medicare, other primary payers and the patient.
SELECT claim_type,
       round(sum(medicare_paid), 0)     AS medicare_paid,
       round(sum(other_payer_paid), 0)  AS other_payer_paid,
       round(sum(beneficiary_paid), 0)  AS beneficiary_paid,
       round(100 * sum(medicare_paid)    / sum(total_allowed), 1) AS pct_medicare,
       round(100 * sum(other_payer_paid) / sum(total_allowed), 1) AS pct_other_payer,
       round(100 * sum(beneficiary_paid) / sum(total_allowed), 1) AS pct_beneficiary
FROM fact_claims GROUP BY ALL ORDER BY medicare_paid DESC;

-- name: cost_by_state
-- Regional variation: Medicare spend per beneficiary by state.
SELECT b.state_abbr, b.state_name,
       count(DISTINCT b.bene_id)                                         AS beneficiaries,
       count(c.claim_id)                                                 AS claims,
       round(sum(c.medicare_paid), 0)                                    AS medicare_paid,
       round(sum(c.medicare_paid) / count(DISTINCT b.bene_id), 0)        AS paid_per_beneficiary,
       round(count(c.claim_id)::DOUBLE / count(DISTINCT b.bene_id), 1)   AS claims_per_beneficiary
FROM dim_beneficiary b
LEFT JOIN fact_claims c USING (bene_id)
WHERE b.state_abbr NOT IN ('OT')
GROUP BY ALL ORDER BY paid_per_beneficiary DESC;

-- name: cost_by_diagnosis
-- Which conditions drive cost (primary diagnosis, grouped by ICD-9 chapter).
SELECT dx_category,
       count(*)                                AS claims,
       round(sum(medicare_paid), 0)            AS medicare_paid,
       round(avg(medicare_paid), 2)            AS avg_paid_per_claim,
       round(100 * sum(medicare_paid) / sum(sum(medicare_paid)) OVER (), 1) AS pct_of_spend
FROM fact_claims
GROUP BY ALL ORDER BY medicare_paid DESC;

-- name: chronic_condition_cost
-- Cost driver: spend rises steeply with the number of chronic conditions.
WITH spend AS (
  SELECT bene_id, sum(medicare_paid) AS paid, count(*) AS claims
  FROM fact_claims GROUP BY bene_id
)
SELECT b.chronic_condition_count,
       count(*)                                    AS beneficiaries,
       round(avg(coalesce(s.paid, 0)), 0)          AS avg_paid_per_beneficiary,
       round(avg(coalesce(s.claims, 0)), 1)        AS avg_claims_per_beneficiary,
       round(100 * sum(coalesce(s.paid,0)) / sum(sum(coalesce(s.paid,0))) OVER (), 1) AS pct_of_spend
FROM dim_beneficiary b LEFT JOIN spend s USING (bene_id)
GROUP BY ALL ORDER BY 1;

-- name: readmissions
-- Potentially avoidable cost: inpatient stays followed by another admission within 30 days.
WITH stays AS (
  SELECT bene_id, claim_id, claim_from_date, claim_thru_date, medicare_paid, dx_category,
         lead(claim_from_date) OVER (PARTITION BY bene_id ORDER BY claim_from_date) AS next_admit,
         lead(medicare_paid)   OVER (PARTITION BY bene_id ORDER BY claim_from_date) AS next_paid
  FROM fact_claims WHERE claim_type = 'Inpatient'
)
SELECT dx_category,
       count(*)                                                              AS index_stays,
       sum(coalesce(next_admit - claim_thru_date BETWEEN 1 AND 30, false)::INT) AS readmits_30d,
       round(100 * avg(coalesce(next_admit - claim_thru_date BETWEEN 1 AND 30, false)::INT), 1) AS readmit_rate_pct,
       round(sum(CASE WHEN next_admit - claim_thru_date BETWEEN 1 AND 30 THEN next_paid END), 0) AS readmit_cost
FROM stays
GROUP BY ALL HAVING count(*) >= 200 ORDER BY readmit_cost DESC NULLS LAST;

-- name: provider_outliers
-- Billing patterns: inpatient facilities whose average paid per stay is far above peers.
WITH p AS (
  SELECT provider_id, count(*) AS stays,
         avg(medicare_paid) AS avg_paid, sum(medicare_paid) AS total_paid,
         avg(utilization_days) AS avg_los_days
  FROM fact_claims WHERE claim_type = 'Inpatient' AND provider_id IS NOT NULL
  GROUP BY provider_id HAVING count(*) >= 30
)
SELECT provider_id, stays,
       round(avg_paid, 0)      AS avg_paid_per_stay,
       round(total_paid, 0)    AS total_paid,
       round(avg_los_days, 1)  AS avg_length_of_stay,
       round((avg_paid - avg(avg_paid) OVER ()) / stddev(avg_paid) OVER (), 2) AS cost_z_score,
       CASE WHEN (avg_paid - avg(avg_paid) OVER ()) / stddev(avg_paid) OVER () > 2 THEN 'High-cost outlier'
            WHEN (avg_paid - avg(avg_paid) OVER ()) / stddev(avg_paid) OVER () < -2 THEN 'Low-cost outlier'
            ELSE 'Typical' END AS outlier_flag
FROM p ORDER BY cost_z_score DESC;

-- name: top_procedures
-- Most frequent physician/outpatient services (HCPCS) and their total cost.
SELECT hcpcs_code, claim_type, count(*) AS claims,
       round(sum(medicare_paid), 0) AS medicare_paid,
       round(avg(medicare_paid), 2) AS avg_paid
FROM fact_claims
WHERE hcpcs_code IS NOT NULL AND hcpcs_code <> ''
GROUP BY ALL ORDER BY medicare_paid DESC LIMIT 25;

-- name: pbi_claims_summary
-- Power BI fact table: claims aggregated to month x type x state x diagnosis x demographics.
SELECT date_trunc('month', c.claim_from_date) AS claim_month, c.claim_year, c.claim_type, c.dx_category,
       b.state_abbr, b.state_name, b.age_band, b.sex, b.race,
       count(*) AS claims,
       count(DISTINCT c.bene_id) AS beneficiaries,
       round(sum(c.medicare_paid), 2)    AS medicare_paid,
       round(sum(c.other_payer_paid), 2) AS other_payer_paid,
       round(sum(c.beneficiary_paid), 2) AS beneficiary_paid
FROM fact_claims c JOIN dim_beneficiary b USING (bene_id)
WHERE c.claim_year BETWEEN 2008 AND 2010
GROUP BY ALL;

-- name: pbi_beneficiaries
-- Power BI dimension: one row per beneficiary with total spend.
SELECT b.*, coalesce(s.claims, 0) AS claims, round(coalesce(s.paid, 0), 2) AS medicare_paid
FROM dim_beneficiary b
LEFT JOIN (SELECT bene_id, count(*) AS claims, sum(medicare_paid) AS paid FROM fact_claims GROUP BY 1) s USING (bene_id);
