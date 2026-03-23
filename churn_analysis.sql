-- ============================================================
-- ANALYSIS QUERIES: Customer Churn Analysis & Retention Dashboard
-- Dataset: Telco Customer Churn (IBM/Kaggle)
-- Author: Devel Sharma
-- Tools: PostgreSQL · Power BI
--
-- Pre-requisite: Run etl_pipeline.sql first to load and
-- prepare the telco_churn production table.
-- ============================================================


-- ============================================================
-- QUERY 1: CORE CHURN METRICS (Multi-CTE Architecture)
-- Overall churn rate, ARPU, and average LTV by churn status
-- ============================================================

-- Overall Churn Rate & ARPU
WITH base AS (
    SELECT
        churn,
        COUNT(*)                        AS customer_count,
        AVG(monthly_charges)            AS avg_monthly_charges,
        AVG(total_charges)              AS avg_total_charges,
        AVG(tenure)                     AS avg_tenure_months
    FROM telco_churn
    GROUP BY churn
),
totals AS (
    SELECT SUM(customer_count) AS grand_total
    FROM base
)
SELECT
    b.churn,
    b.customer_count,
    ROUND(b.customer_count::NUMERIC / t.grand_total * 100, 2)   AS churn_rate_pct,
    ROUND(b.avg_monthly_charges, 2)                              AS arpu,
    ROUND(b.avg_total_charges, 2)                                AS avg_ltv,
    ROUND(b.avg_tenure_months, 1)                                AS avg_tenure_months
FROM base b
CROSS JOIN totals t
ORDER BY b.churn DESC;


-- ============================================================
-- QUERY 2: CHURN BY CONTRACT TYPE
-- ============================================================

WITH contract_churn AS (
    SELECT
        contract,
        churn,
        COUNT(*) AS customer_count
    FROM telco_churn
    GROUP BY contract, churn
),
contract_totals AS (
    SELECT
        contract,
        SUM(customer_count) AS total_in_segment
    FROM contract_churn
    GROUP BY contract
)
SELECT
    cc.contract,
    cc.churn,
    cc.customer_count,
    ct.total_in_segment,
    ROUND(cc.customer_count::NUMERIC / ct.total_in_segment * 100, 2) AS churn_rate_pct
FROM contract_churn cc
JOIN contract_totals ct ON cc.contract = ct.contract
ORDER BY cc.contract, cc.churn DESC;


-- ============================================================
-- QUERY 3: CHURN BY TENURE SEGMENT (Window Function)
-- ============================================================

WITH tenure_segmented AS (
    SELECT
        customer_id,
        churn,
        monthly_charges,
        tenure,
        CASE
            WHEN tenure BETWEEN 0  AND 12 THEN '0-12 months'
            WHEN tenure BETWEEN 13 AND 24 THEN '13-24 months'
            WHEN tenure BETWEEN 25 AND 48 THEN '25-48 months'
            ELSE '49+ months'
        END AS tenure_segment
    FROM telco_churn
),
segment_summary AS (
    SELECT
        tenure_segment,
        churn,
        COUNT(*) AS customer_count,
        ROUND(AVG(monthly_charges), 2) AS avg_monthly_charges
    FROM tenure_segmented
    GROUP BY tenure_segment, churn
),
segment_totals AS (
    SELECT
        tenure_segment,
        SUM(customer_count) AS total_in_segment
    FROM segment_summary
    GROUP BY tenure_segment
)
SELECT
    ss.tenure_segment,
    ss.churn,
    ss.customer_count,
    st.total_in_segment,
    ROUND(ss.customer_count::NUMERIC / st.total_in_segment * 100, 2) AS churn_rate_pct,
    ss.avg_monthly_charges                                            AS arpu,
    -- Running total of churned customers by tenure band
    SUM(ss.customer_count) FILTER (WHERE ss.churn = 'Yes')
        OVER (ORDER BY ss.tenure_segment)                             AS running_churned_total
FROM segment_summary ss
JOIN segment_totals st ON ss.tenure_segment = st.tenure_segment
ORDER BY ss.tenure_segment, ss.churn DESC;


-- ============================================================
-- QUERY 4: CHURN BY MONTHLY SPEND SEGMENT
-- ============================================================

WITH spend_segmented AS (
    SELECT
        customer_id,
        churn,
        monthly_charges,
        CASE
            WHEN monthly_charges < 30  THEN 'Low (<$30)'
            WHEN monthly_charges < 60  THEN 'Mid ($30-$60)'
            WHEN monthly_charges < 90  THEN 'High ($60-$90)'
            ELSE 'Premium ($90+)'
        END AS spend_segment
    FROM telco_churn
),
spend_summary AS (
    SELECT
        spend_segment,
        churn,
        COUNT(*) AS customer_count,
        ROUND(AVG(monthly_charges), 2) AS avg_charges
    FROM spend_segmented
    GROUP BY spend_segment, churn
),
spend_totals AS (
    SELECT spend_segment, SUM(customer_count) AS total_in_segment
    FROM spend_summary
    GROUP BY spend_segment
)
SELECT
    ss.spend_segment,
    ss.churn,
    ss.customer_count,
    st.total_in_segment,
    ROUND(ss.customer_count::NUMERIC / st.total_in_segment * 100, 2) AS churn_rate_pct,
    ss.avg_charges AS arpu
FROM spend_summary ss
JOIN spend_totals st ON ss.spend_segment = st.spend_segment
ORDER BY ss.spend_segment, ss.churn DESC;


-- ============================================================
-- QUERY 5: AT-RISK CUSTOMER PROFILES (Window Functions)
-- ============================================================
-- Identifies customers with high churn-likelihood:
-- Month-to-month contract, high charges, short tenure

WITH customer_risk AS (
    SELECT
        customer_id,
        contract,
        tenure,
        monthly_charges,
        internet_service,
        tech_support,
        churn,
        -- Percentile rank by monthly charges (higher spend = higher rank)
        PERCENT_RANK() OVER (ORDER BY monthly_charges)          AS spend_percentile,
        -- Rank within contract type by monthly charges
        RANK() OVER (
            PARTITION BY contract
            ORDER BY monthly_charges DESC
        )                                                        AS rank_in_contract,
        -- Average charges across full customer base
        AVG(monthly_charges) OVER ()                            AS overall_avg_charges,
        -- Average charges within contract segment
        AVG(monthly_charges) OVER (PARTITION BY contract)       AS contract_avg_charges
    FROM telco_churn
),
risk_scored AS (
    SELECT
        *,
        CASE
            WHEN contract = 'Month-to-month'
             AND tenure < 12
             AND monthly_charges > overall_avg_charges
            THEN 'High Risk'
            WHEN contract = 'Month-to-month'
             AND tenure BETWEEN 12 AND 24
            THEN 'Medium Risk'
            ELSE 'Lower Risk'
        END AS risk_tier
    FROM customer_risk
)
SELECT
    risk_tier,
    churn,
    COUNT(*)                                     AS customer_count,
    ROUND(AVG(monthly_charges)::NUMERIC, 2)               AS avg_monthly_charges,
    ROUND(AVG(tenure)::NUMERIC, 1)                        AS avg_tenure_months,
    ROUND((AVG(spend_percentile) * 100)::NUMERIC, 1)        AS avg_spend_percentile
FROM risk_scored
GROUP BY risk_tier, churn
ORDER BY risk_tier, churn DESC;


-- ============================================================
-- QUERY 6: RETENTION DRIVER ANALYSIS
-- ============================================================
-- Compares churn rate across key service features

WITH tech_support_churn AS (
    SELECT 'Tech Support'   AS feature,
           tech_support     AS feature_value,
           churn,
           COUNT(*)         AS cnt
    FROM telco_churn
    WHERE tech_support != 'No internet service'
    GROUP BY tech_support, churn
),
online_security_churn AS (
    SELECT 'Online Security' AS feature,
           online_security   AS feature_value,
           churn,
           COUNT(*)          AS cnt
    FROM telco_churn
    WHERE online_security != 'No internet service'
    GROUP BY online_security, churn
),
paperless_billing_churn AS (
    SELECT 'Paperless Billing' AS feature,
           paperless_billing   AS feature_value,
           churn,
           COUNT(*)            AS cnt
    FROM telco_churn
    GROUP BY paperless_billing, churn
),
senior_citizen_churn AS (
    SELECT 'Senior Citizen'  AS feature,
           CASE WHEN senior_citizen = 1 THEN 'Yes' ELSE 'No' END AS feature_value,
           churn,
           COUNT(*)          AS cnt
    FROM telco_churn
    GROUP BY senior_citizen, churn
),
feature_churn_combined AS (
    SELECT * FROM tech_support_churn
    UNION ALL
    SELECT * FROM online_security_churn
    UNION ALL
    SELECT * FROM paperless_billing_churn
    UNION ALL
    SELECT * FROM senior_citizen_churn
),
feature_segment_totals AS (
    SELECT feature, feature_value, SUM(cnt) AS total
    FROM feature_churn_combined
    GROUP BY feature, feature_value
)
SELECT
    fcd.feature,
    fcd.feature_value,
    fcd.churn,
    fcd.cnt                                          AS customer_count,
    fst.total                                        AS segment_total,
    ROUND(fcd.cnt::NUMERIC / fst.total * 100, 2)     AS churn_rate_pct
FROM feature_churn_combined fcd
JOIN feature_segment_totals fst
    ON fcd.feature = fst.feature
    AND fcd.feature_value = fst.feature_value
ORDER BY fcd.feature, fcd.feature_value, fcd.churn DESC;


-- ============================================================
-- QUERY 7: POWER BI EXPORT VIEW
-- ============================================================
-- Flat enriched table with all fields and derived segments
-- for direct Power BI connection

CREATE OR REPLACE VIEW vw_churn_dashboard AS
SELECT
    customer_id,
    gender,
    CASE WHEN senior_citizen = 1 THEN 'Yes' ELSE 'No' END  AS senior_citizen,
    partner,
    dependents,
    tenure,
    CASE
        WHEN tenure BETWEEN 0  AND 12 THEN '0-12 months'
        WHEN tenure BETWEEN 13 AND 24 THEN '13-24 months'
        WHEN tenure BETWEEN 25 AND 48 THEN '25-48 months'
        ELSE '49+ months'
    END                                                     AS tenure_segment,
    contract,
    internet_service,
    tech_support,
    online_security,
    paperless_billing,
    payment_method,
    monthly_charges,
    total_charges,
	CASE
	    WHEN monthly_charges < 30  THEN 'Low (<$30)'
	    WHEN monthly_charges < 60  THEN 'Mid ($30-$60)'
	    WHEN monthly_charges < 90  THEN 'High ($60-$90)'
	    ELSE 'Premium ($90+)'
	END AS spend_segment, 
    churn,
    CASE WHEN churn = 'Yes' THEN 1 ELSE 0 END               AS churn_flag
FROM telco_churn;
