-- ============================================================
-- ETL PIPELINE: Customer Churn Analysis
-- Dataset: Telco Customer Churn (IBM/Kaggle)
-- Author: Devel Sharma
-- Tools: PostgreSQL
--
-- Pipeline Stages:
--   STAGE 1 — Extract   : Create staging table & load raw CSV
--   STAGE 2 — Transform : Validate, clean & cast data
--   STAGE 3 — Load      : Insert into typed production table
-- ============================================================


-- ============================================================
-- STAGE 1: EXTRACT
-- Create staging table (all TEXT) and load raw CSV data
-- All columns typed as TEXT to prevent import errors on
-- dirty/blank values before we have a chance to inspect them
-- ============================================================

DROP TABLE IF EXISTS telco_stage;

CREATE TABLE telco_stage (
    customer_id         TEXT,
    gender              TEXT,
    senior_citizen      TEXT,
    partner             TEXT,
    dependents          TEXT,
    tenure              TEXT,
    phone_service       TEXT,
    multiple_lines      TEXT,
    internet_service    TEXT,
    online_security     TEXT,
    online_backup       TEXT,
    device_protection   TEXT,
    tech_support        TEXT,
    streaming_tv        TEXT,
    streaming_movies    TEXT,
    contract            TEXT,
    paperless_billing   TEXT,
    payment_method      TEXT,
    monthly_charges     TEXT,
    total_charges       TEXT,
    churn               TEXT
);

-- Load raw CSV into staging table
-- Update the file path to match your local directory
\copy telco_stage
FROM 'FULL_PATH_TO_FILE/Telco-Customer-Churn.csv'
WITH (
    FORMAT csv,
    HEADER true,
    DELIMITER ',',
    QUOTE '"'
);

-- Confirm row count after load (expect 7,043)
SELECT COUNT(*) AS rows_loaded FROM telco_stage;


-- ============================================================
-- STAGE 2: TRANSFORM
-- Data quality checks and cleaning before loading into
-- the production table with strict data types
-- ============================================================

-- ------------------------------------------------------------
-- 2a. ROW COUNT & NULL CHECK
-- ------------------------------------------------------------
SELECT COUNT(*) AS total_rows FROM telco_stage;

SELECT COUNT(*) AS null_or_blank_total_charges
FROM telco_stage
WHERE total_charges = '' OR total_charges IS NULL;


-- ------------------------------------------------------------
-- 2b. INSPECT BLANK ROWS (total_charges)
-- Blank total_charges exists for new customers with 0 tenure
-- ------------------------------------------------------------
SELECT *
FROM telco_stage
WHERE total_charges = ''
LIMIT 5;

-- Confirm using TRIM (catches whitespace-only values)
SELECT COUNT(*) AS whitespace_total_charges
FROM telco_stage
WHERE TRIM(total_charges) = '';

-- Check distinct lengths to detect hidden characters
SELECT DISTINCT LENGTH(total_charges) AS char_length
FROM telco_stage
ORDER BY 1;


-- ------------------------------------------------------------
-- 2c. VALIDATE NUMERIC COLUMNS
-- Ensure monthly_charges, tenure, senior_citizen contain
-- only valid numeric values before casting
-- ------------------------------------------------------------

-- Should return 0 (no bad values)
SELECT COUNT(*) AS invalid_monthly_charges
FROM telco_stage
WHERE monthly_charges !~ '^[0-9]+(\.[0-9]+)?$';

-- Should return 0 (no bad values)
SELECT COUNT(*) AS invalid_tenure
FROM telco_stage
WHERE tenure !~ '^[0-9]+$';

-- Should return 0 (no bad values)
SELECT COUNT(*) AS invalid_senior_citizen
FROM telco_stage
WHERE senior_citizen !~ '^[0-9]+$';


-- ------------------------------------------------------------
-- 2d. CLEAN: Standardize blank total_charges to NULL
-- NULL is correct here — these customers have no charge history
-- ------------------------------------------------------------
UPDATE telco_stage
SET total_charges = NULL
WHERE TRIM(total_charges) = '';

-- Confirm fix — should return 0
SELECT COUNT(*) AS remaining_blank_total_charges
FROM telco_stage
WHERE TRIM(total_charges) = '';


-- ============================================================
-- STAGE 3: LOAD
-- Create production table with proper data types and
-- insert cleaned, validated data from staging
-- ============================================================

DROP TABLE IF EXISTS telco_churn;

CREATE TABLE telco_churn (
    customer_id         VARCHAR(20) PRIMARY KEY,
    gender              VARCHAR(10),
    senior_citizen      INT,            -- 0 = No, 1 = Yes
    partner             VARCHAR(5),
    dependents          VARCHAR(5),
    tenure              INT,            -- months as customer
    phone_service       VARCHAR(5),
    multiple_lines      VARCHAR(20),
    internet_service    VARCHAR(20),
    online_security     VARCHAR(20),
    online_backup       VARCHAR(20),
    device_protection   VARCHAR(20),
    tech_support        VARCHAR(20),
    streaming_tv        VARCHAR(20),
    streaming_movies    VARCHAR(20),
    contract            VARCHAR(20),    -- Month-to-month, One year, Two year
    paperless_billing   VARCHAR(5),
    payment_method      VARCHAR(30),
    monthly_charges     NUMERIC(8,2),
    total_charges       NUMERIC(10,2),  -- NULL for new customers is expected
    churn               VARCHAR(5)      -- Yes / No
);

-- Insert from staging with explicit type casting
INSERT INTO telco_churn
SELECT
    customer_id,
    gender,
    senior_citizen::INT,
    partner,
    dependents,
    tenure::INT,
    phone_service,
    multiple_lines,
    internet_service,
    online_security,
    online_backup,
    device_protection,
    tech_support,
    streaming_tv,
    streaming_movies,
    contract,
    paperless_billing,
    payment_method,
    monthly_charges::NUMERIC,
    total_charges::NUMERIC,     -- NULLs cast cleanly
    churn
FROM telco_stage;


-- ------------------------------------------------------------
-- LOAD VALIDATION
-- Final checks to confirm production table is clean & complete
-- ------------------------------------------------------------

-- Row count (expect 7,043)
SELECT COUNT(*) AS total_rows_loaded FROM telco_churn;

-- NULL summary across key columns
SELECT
    COUNT(*)                                            AS total_rows,
    COUNT(*) FILTER (WHERE customer_id IS NULL)         AS null_customer_id,
    COUNT(*) FILTER (WHERE tenure IS NULL)              AS null_tenure,
    COUNT(*) FILTER (WHERE monthly_charges IS NULL)     AS null_monthly_charges,
    COUNT(*) FILTER (WHERE total_charges IS NULL)       AS null_total_charges,
    COUNT(*) FILTER (WHERE churn IS NULL)               AS null_churn
FROM telco_churn;

-- Sample preview
SELECT * FROM telco_churn LIMIT 5;
