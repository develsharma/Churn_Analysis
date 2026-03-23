# Customer Churn Analysis & Retention Dashboard
**PostgreSQL · Power BI · DAX**

> End-to-end churn analytics project — from raw customer data to an interactive retention dashboard with actionable business recommendations and quantified financial impact.

---

## Project Overview

Customer churn is one of the highest-cost problems in subscription businesses. This project analyzes **7,043 telecom customers** to uncover *why* customers leave, *who* is most at risk, and *what* levers drive retention — translating SQL-driven insights into a business-ready Power BI dashboard with prioritized retention recommendations.

**Key questions answered:**
- What is the overall churn rate, and how does it vary by contract type?
- Which tenure and spend segments have the highest churn risk?
- What is the ARPU (Average Revenue Per User) of churned vs. retained customers?
- Which service features (tech support, online security, billing method) are strongest retention drivers?
- Who are the highest-risk active customers right now?
- What is the financial impact of reducing churn by 5%?

---

## Tech Stack

| Layer | Tool |
|---|---|
| Data Storage & Querying | PostgreSQL |
| Analytics | Advanced SQL (CTEs, Window Functions, RANK, PERCENT_RANK) |
| Visualization | Power BI |
| DAX Measures | Churn Rate %, Revenue Lost, Financial Simulation |
| Dataset | [IBM Telco Customer Churn — Kaggle](https://www.kaggle.com/datasets/blastchar/telco-customer-churn) |

---

## Repository Structure

```
customer-churn-analysis/
│
├── data/
│   └── WA_Fn-UseC_-Telco-Customer-Churn.csv   # Raw dataset (7,043 rows)
│
├── sql/
│   ├── etl_pipeline.sql                        # Stage 1–3: Extract, Transform, Load
│   └── churn_analysis.sql                      # Analysis queries (multi-CTE architecture)
│
├── dashboard/
│   └── churn_dashboard.pbix                    # Power BI dashboard file (5 pages)
│   └── dashboard_preview.pdf                   # Dashboard export (all 5 pages)
│
└── README.md
```

---

## SQL Architecture

The project is split across two SQL files following a professional **ETL → Analysis** separation:

### File 1: `etl_pipeline.sql` — Data Engineering Layer

Implements a **staging → production** pattern used in real-world data pipelines:

| Stage | Description |
|---|---|
| **Extract** | Creates a TEXT-typed staging table and loads raw CSV — safe landing zone that never fails on dirty data |
| **Transform** | Validates numeric columns with regex, detects blank/whitespace values, standardizes NULLs |
| **Load** | Casts all columns to proper types and inserts into the typed production table with final validation |

### File 2: `churn_analysis.sql` — Analytics Layer

Structured in 7 sequential queries using a **multi-CTE architecture** — each query builds on a chain of CTEs to keep logic modular, readable, and performant.

### Techniques Used
- **Multi-layer CTEs** — separating segmentation, aggregation, and ratio calculation into distinct logical layers
- **Window Functions** — `PERCENT_RANK()` for spend percentile scoring, `RANK() OVER (PARTITION BY ...)` for within-segment ranking, `AVG() OVER ()` for row-level comparison against aggregates
- **Filtered Aggregation** — `COUNT(*) FILTER (WHERE churn = 'Yes')` for clean conditional counts
- **CROSS JOIN for totals** — avoids subquery repetition when computing percentage shares
- **UNION ALL** — consolidates multi-feature churn rate analysis into a single result set
- **CREATE VIEW** — exports a flat, enriched table ready for Power BI connection

### Query Summary — `churn_analysis.sql`

| Query | Purpose |
|---|---|
| 1 | Overall churn rate, ARPU & average LTV (churned vs. retained) |
| 2 | Churn by contract type |
| 3 | Churn by tenure segment |
| 4 | Churn by monthly spend segment |
| 5 | At-risk customer profiling using PERCENT_RANK & RANK |
| 6 | Retention driver analysis across 4 service features |
| 7 | Power BI export view (`vw_churn_dashboard`) |

---

## DAX Measures

```dax
Total Customers = COUNTROWS('vw_churn_dashboard')

Churned Customers =
CALCULATE(
    COUNTROWS('vw_churn_dashboard'),
    'vw_churn_dashboard'[churn] = "Yes"
)

Churn Rate % = DIVIDE([Churned Customers], [Total Customers], 0)

Monthly Revenue Lost =
CALCULATE(
    SUM('vw_churn_dashboard'[monthly_charges]),
    'vw_churn_dashboard'[churn] = "Yes"
)

MTM Customers =
CALCULATE(
    [Total Customers],
    'vw_churn_dashboard'[contract] = "Month-to-month"
)

Customers Saved 5% = ROUND([MTM Customers] * 0.05, 0)

Monthly Revenue Saved =
[Customers Saved 5%] *
CALCULATE(
    AVERAGE('vw_churn_dashboard'[monthly_charges]),
    'vw_churn_dashboard'[contract] = "Month-to-month"
)

Annual Revenue Saved = [Monthly Revenue Saved] * 12
```

---

## Key Findings

| Insight | Detail |
|---|---|
| **Overall Churn Rate** | 26.54% — 1,869 customers lost per month |
| **Monthly Revenue Lost** | $139,130 recurring every month |
| **Contract effect** | Month-to-month: 42.71% churn vs two-year: 2.83% — **15x difference** |
| **Tenure effect** | 0-12 months: 47.44% churn vs 49+ months: 9.51% — **5x difference** |
| **Spend paradox** | High ($60-90) churns at 33.74% vs Premium ($90+) at 32.86% — value perception gap |
| **Payment method** | Electronic check: 45.29% vs credit card auto-pay: 15.24% — **3x difference** |
| **Retention drivers** | Tech Support reduces churn from 41.64% to 15.17% — nearly 3x improvement |
| **Fiber optic risk** | Fiber optic churn at 41.89% vs DSL 18.96% — premium service dissatisfaction |

---

## Power BI Dashboard

The dashboard is organized across **5 report pages**:

**Page 1 — Executive Summary**
KPI cards: Churn Rate %, Churned Customers, Monthly Revenue Lost, Average Revenue Per User. Churn by contract type and churn by tenure segment — the two strongest predictors at a glance.

**Page 2 — Segment Analysis**
Churn rate by spend segment, internet service type and payment method. Reveals fiber optic and electronic check customers as disproportionately high risk.

**Page 3 — Retention Drivers**
Churn rate comparison for Tech Support, Online Security, Paperless Billing and Senior Citizen segments. Customers without Tech Support or Online Security churn at nearly 3x the rate of those with these services.

**Page 4 — At-Risk Customers**
Interactive filterable table with 4 slicers (Contract, Churn, Spend Segment, Tenure Segment). Default filters load the highest priority retention call list — month-to-month, active, premium spend, early tenure.

**Page 5 — Recommendations & Business Impact**
Three prioritized retention actions derived from the analysis with a financial simulation showing the revenue impact of a 5% churn reduction on month-to-month customers.

### Dashboard Setup

1. Open `churn_dashboard.pbix` in Power BI Desktop
2. Go to **Transform Data → Data Source Settings**
3. Update the PostgreSQL connection to your local server
4. Point to the `vw_churn_dashboard` view
5. Refresh data

---

## How to Run

### Prerequisites
- PostgreSQL 13+
- Power BI Desktop (free)
- Dataset: [Download from Kaggle](https://www.kaggle.com/datasets/blastchar/telco-customer-churn)

### Steps

```sql
-- 1. Create database
CREATE DATABASE churn_analysis;

-- 2. Run the ETL pipeline (update file path inside the script first)
-- psql -d churn_analysis -f sql/etl_pipeline.sql

-- 3. Run the analysis queries
-- psql -d churn_analysis -f sql/churn_analysis.sql

-- 4. Connect Power BI to the vw_churn_dashboard view
```

---

## Business Recommendations

Based on the analysis, three retention strategies with the strongest evidence:

**1. Retention Through Contract Commitment**
Month-to-month customers churn at 42.71% vs 2.83% for two-year contracts. Target customers in their first 12 months with discounted annual plan upgrade incentives — the 0-12 month window is critical, with nearly half of new customers churning before completing their first year.

**2. Service Bundling as Retention Tool**
Customers without Tech Support churn at 41.64% vs 15.17% with it. Customers without Online Security churn at 41.77% vs 14.61% with it. Offering a discounted bundle at onboarding — priority for fiber optic customers — addresses both retention and revenue simultaneously.

**3. Payment Method Migration Strategy**
Electronic check customers churn at 45.29% vs 15-19% for automatic payment methods. Incentivize migration to credit card or bank transfer auto-pay with a small monthly discount — reduces payment friction and increases passive commitment.

---

## Financial Impact Simulation

A 5% reduction in month-to-month churn rate:

| Metric | Value |
|---|---|
| Month-to-month customers | 3,875 |
| Customers retained | 194 |
| Monthly revenue saved | $12,880 |
| **Annual revenue saved** | **$154,580** |

---

## About

**Devel Sharma** — Data Analyst | PostgreSQL · Power BI · Amazon Redshift  
Ontario, Canada  
[LinkedIn](https://linkedin.com/in/devdevel) · [GitHub](https://github.com/DevelSharma)
