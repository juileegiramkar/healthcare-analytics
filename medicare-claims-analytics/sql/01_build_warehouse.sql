-- Medicare claims warehouse (DuckDB). {RAW} is replaced with the raw data folder.
-- Grain: one row per claim in fact_claims, one row per beneficiary in dim_beneficiary.

------------------------------------------------------------------------------
-- Reference: SSA state codes used by DE-SynPUF
------------------------------------------------------------------------------
CREATE OR REPLACE TABLE dim_state AS
SELECT * FROM (VALUES
 (1,'AL','Alabama'),(2,'AK','Alaska'),(3,'AZ','Arizona'),(4,'AR','Arkansas'),(5,'CA','California'),
 (6,'CO','Colorado'),(7,'CT','Connecticut'),(8,'DE','Delaware'),(9,'DC','District of Columbia'),(10,'FL','Florida'),
 (11,'GA','Georgia'),(12,'HI','Hawaii'),(13,'ID','Idaho'),(14,'IL','Illinois'),(15,'IN','Indiana'),
 (16,'IA','Iowa'),(17,'KS','Kansas'),(18,'KY','Kentucky'),(19,'LA','Louisiana'),(20,'ME','Maine'),
 (21,'MD','Maryland'),(22,'MA','Massachusetts'),(23,'MI','Michigan'),(24,'MN','Minnesota'),(25,'MS','Mississippi'),
 (26,'MO','Missouri'),(27,'MT','Montana'),(28,'NE','Nebraska'),(29,'NV','Nevada'),(30,'NH','New Hampshire'),
 (31,'NJ','New Jersey'),(32,'NM','New Mexico'),(33,'NY','New York'),(34,'NC','North Carolina'),(35,'ND','North Dakota'),
 (36,'OH','Ohio'),(37,'OK','Oklahoma'),(38,'OR','Oregon'),(39,'PA','Pennsylvania'),(40,'PR','Puerto Rico'),
 (41,'RI','Rhode Island'),(42,'SC','South Carolina'),(43,'SD','South Dakota'),(44,'TN','Tennessee'),(45,'TX','Texas'),
 (46,'UT','Utah'),(47,'VT','Vermont'),(48,'VI','Virgin Islands'),(49,'VA','Virginia'),(50,'WA','Washington'),
 (51,'WV','West Virginia'),(52,'WI','Wisconsin'),(53,'WY','Wyoming'),(54,'OT','Other')
) t(state_code, state_abbr, state_name);

------------------------------------------------------------------------------
-- Beneficiaries: latest available year (2009, else 2008)
------------------------------------------------------------------------------
CREATE OR REPLACE TABLE stg_beneficiary AS
SELECT *, 2008 AS file_year FROM read_csv_auto('{RAW}/DE1_0_2008_Beneficiary_Summary_File_Sample_1.csv', all_varchar=true)
UNION ALL BY NAME
SELECT *, 2009 AS file_year FROM read_csv_auto('{RAW}/DE1_0_2009_Beneficiary_Summary_File_Sample_1.csv', all_varchar=true);

CREATE OR REPLACE TABLE dim_beneficiary AS
SELECT
  DESYNPUF_ID                                        AS bene_id,
  CAST(substr(BENE_BIRTH_DT,1,4) AS INT)             AS birth_year,
  2009 - CAST(substr(BENE_BIRTH_DT,1,4) AS INT)      AS age_2009,
  CASE WHEN 2009 - CAST(substr(BENE_BIRTH_DT,1,4) AS INT) < 65 THEN 'Under 65'
       WHEN 2009 - CAST(substr(BENE_BIRTH_DT,1,4) AS INT) < 75 THEN '65-74'
       WHEN 2009 - CAST(substr(BENE_BIRTH_DT,1,4) AS INT) < 85 THEN '75-84'
       ELSE '85+' END                                AS age_band,
  CASE BENE_SEX_IDENT_CD WHEN '1' THEN 'Male' ELSE 'Female' END AS sex,
  CASE BENE_RACE_CD WHEN '1' THEN 'White' WHEN '2' THEN 'Black' WHEN '3' THEN 'Other' WHEN '5' THEN 'Hispanic' ELSE 'Unknown' END AS race,
  s.state_abbr, s.state_name,
  BENE_ESRD_IND = 'Y'                                AS has_esrd,
  SP_ALZHDMTA = '1' AS has_alzheimers, SP_CHF = '1' AS has_chf, SP_CHRNKIDN = '1' AS has_ckd,
  SP_CNCR = '1' AS has_cancer, SP_COPD = '1' AS has_copd, SP_DEPRESSN = '1' AS has_depression,
  SP_DIABETES = '1' AS has_diabetes, SP_ISCHMCHT = '1' AS has_ischemic_heart, SP_OSTEOPRS = '1' AS has_osteoporosis,
  SP_RA_OA = '1' AS has_arthritis, SP_STRKETIA = '1' AS has_stroke,
  (SP_ALZHDMTA='1')::INT + (SP_CHF='1')::INT + (SP_CHRNKIDN='1')::INT + (SP_CNCR='1')::INT + (SP_COPD='1')::INT
  + (SP_DEPRESSN='1')::INT + (SP_DIABETES='1')::INT + (SP_ISCHMCHT='1')::INT + (SP_OSTEOPRS='1')::INT
  + (SP_RA_OA='1')::INT + (SP_STRKETIA='1')::INT    AS chronic_condition_count
FROM stg_beneficiary b
LEFT JOIN dim_state s ON s.state_code = CAST(b.SP_STATE_CODE AS INT)
QUALIFY row_number() OVER (PARTITION BY DESYNPUF_ID ORDER BY file_year DESC) = 1;

------------------------------------------------------------------------------
-- Claims: inpatient + outpatient (institutional) + carrier (physician/supplier)
-- Payer split: Medicare paid / other primary payer paid / beneficiary cost share
------------------------------------------------------------------------------
CREATE OR REPLACE TABLE fact_claims AS
WITH ip AS (
  SELECT * FROM read_csv_auto('{RAW}/DE1_0_2008_to_2010_Inpatient_Claims_Sample_1.csv', all_varchar=true)
), op AS (
  SELECT * FROM read_csv_auto('{RAW}/DE1_0_2008_to_2010_Outpatient_Claims_Sample_1.csv', all_varchar=true)
), car AS (
  SELECT * FROM read_csv(['{RAW}/DE1_0_2008_to_2010_Carrier_Claims_Sample_1A.csv',
                          '{RAW}/DE1_0_2008_to_2010_Carrier_Claims_Sample_1B.csv'], header=true, all_varchar=true)
)
SELECT 'Inpatient' AS claim_type, CLM_ID AS claim_id, DESYNPUF_ID AS bene_id,
       strptime(CLM_FROM_DT,'%Y%m%d')::DATE AS claim_from_date,
       strptime(CLM_THRU_DT,'%Y%m%d')::DATE AS claim_thru_date,
       PRVDR_NUM AS provider_id, AT_PHYSN_NPI AS physician_npi,
       ICD9_DGNS_CD_1 AS primary_dx, CLM_DRG_CD AS drg_code, NULL AS hcpcs_code,
       TRY_CAST(CLM_UTLZTN_DAY_CNT AS INT) AS utilization_days,
       COALESCE(TRY_CAST(CLM_PMT_AMT AS DOUBLE),0) AS medicare_paid,
       COALESCE(TRY_CAST(NCH_PRMRY_PYR_CLM_PD_AMT AS DOUBLE),0) AS other_payer_paid,
       COALESCE(TRY_CAST(NCH_BENE_IP_DDCTBL_AMT AS DOUBLE),0) + COALESCE(TRY_CAST(NCH_BENE_PTA_COINSRNC_LBLTY_AM AS DOUBLE),0)
         + COALESCE(TRY_CAST(NCH_BENE_BLOOD_DDCTBL_LBLTY_AM AS DOUBLE),0) AS beneficiary_paid
FROM ip WHERE CLM_FROM_DT IS NOT NULL
UNION ALL
SELECT 'Outpatient', CLM_ID, DESYNPUF_ID,
       strptime(CLM_FROM_DT,'%Y%m%d')::DATE, strptime(CLM_THRU_DT,'%Y%m%d')::DATE,
       PRVDR_NUM, AT_PHYSN_NPI, ICD9_DGNS_CD_1, NULL, HCPCS_CD_1, NULL,
       COALESCE(TRY_CAST(CLM_PMT_AMT AS DOUBLE),0),
       COALESCE(TRY_CAST(NCH_PRMRY_PYR_CLM_PD_AMT AS DOUBLE),0),
       COALESCE(TRY_CAST(NCH_BENE_PTB_DDCTBL_AMT AS DOUBLE),0) + COALESCE(TRY_CAST(NCH_BENE_PTB_COINSRNC_AMT AS DOUBLE),0)
         + COALESCE(TRY_CAST(NCH_BENE_BLOOD_DDCTBL_LBLTY_AM AS DOUBLE),0)
FROM op WHERE CLM_FROM_DT IS NOT NULL
UNION ALL
SELECT 'Carrier', CLM_ID, DESYNPUF_ID,
       strptime(CLM_FROM_DT,'%Y%m%d')::DATE, strptime(CLM_THRU_DT,'%Y%m%d')::DATE,
       TAX_NUM_1, PRF_PHYSN_NPI_1, ICD9_DGNS_CD_1, NULL, HCPCS_CD_1, NULL,
       {CARRIER_MEDICARE}, {CARRIER_PRIMARY}, {CARRIER_BENE}
FROM car WHERE CLM_FROM_DT IS NOT NULL;

ALTER TABLE fact_claims ADD COLUMN claim_year INT;
UPDATE fact_claims SET claim_year = year(claim_from_date);
ALTER TABLE fact_claims ADD COLUMN total_allowed DOUBLE;
UPDATE fact_claims SET total_allowed = medicare_paid + other_payer_paid + beneficiary_paid;

------------------------------------------------------------------------------
-- Diagnosis grouping: ICD-9-CM chapter from the primary diagnosis code
------------------------------------------------------------------------------
CREATE OR REPLACE MACRO icd9_chapter(dx) AS
  CASE
    WHEN dx IS NULL OR dx = '' THEN 'Unknown'
    WHEN upper(dx[1]) = 'V' THEN 'Supplementary / Preventive (V codes)'
    WHEN upper(dx[1]) = 'E' THEN 'External Causes of Injury'
    WHEN TRY_CAST(substr(dx,1,3) AS INT) IS NULL THEN 'Unknown'
    WHEN CAST(substr(dx,1,3) AS INT) < 140 THEN 'Infectious & Parasitic'
    WHEN CAST(substr(dx,1,3) AS INT) < 240 THEN 'Neoplasms (Cancer)'
    WHEN CAST(substr(dx,1,3) AS INT) < 280 THEN 'Endocrine & Metabolic (incl. Diabetes)'
    WHEN CAST(substr(dx,1,3) AS INT) < 290 THEN 'Blood Disorders'
    WHEN CAST(substr(dx,1,3) AS INT) < 320 THEN 'Mental Disorders'
    WHEN CAST(substr(dx,1,3) AS INT) < 390 THEN 'Nervous System & Sense Organs'
    WHEN CAST(substr(dx,1,3) AS INT) < 460 THEN 'Circulatory (Heart & Vessels)'
    WHEN CAST(substr(dx,1,3) AS INT) < 520 THEN 'Respiratory'
    WHEN CAST(substr(dx,1,3) AS INT) < 580 THEN 'Digestive'
    WHEN CAST(substr(dx,1,3) AS INT) < 630 THEN 'Genitourinary (incl. Kidney)'
    WHEN CAST(substr(dx,1,3) AS INT) < 680 THEN 'Pregnancy & Childbirth'
    WHEN CAST(substr(dx,1,3) AS INT) < 710 THEN 'Skin'
    WHEN CAST(substr(dx,1,3) AS INT) < 740 THEN 'Musculoskeletal'
    WHEN CAST(substr(dx,1,3) AS INT) < 760 THEN 'Congenital'
    WHEN CAST(substr(dx,1,3) AS INT) < 780 THEN 'Perinatal'
    WHEN CAST(substr(dx,1,3) AS INT) < 800 THEN 'Symptoms & Ill-defined Conditions'
    ELSE 'Injury & Poisoning'
  END;

ALTER TABLE fact_claims ADD COLUMN dx_category VARCHAR;
UPDATE fact_claims SET dx_category = icd9_chapter(primary_dx);

DROP TABLE stg_beneficiary;
