# PakPharma | Sales, Profit & Demand Intelligence

**A business-focused data analytics case study using simulated pharmaceutical sales data from Pakistan.**

This project demonstrates how a Data Analyst can turn transactional sales data into business insights: identify profit leakage, investigate branch-level losses, evaluate a sales promotion, and support inventory planning with demand forecasts.

**Tools:** SQL (PostgreSQL) · Python · Pandas · NumPy · SciPy · scikit-learn · HTML · CSS · JavaScript · Chart.js · Power BI theme

### 🚀 Live Interactive Dashboard

[**Open PakPharma Dashboard**](https://htmlpreview.github.io/?https://github.com/shaikhurrehman72814-dev/Pakpharma-sales-profit-demand-intelligence/blob/main/PakPharma-Dashboard..html.html) — view the interactive dashboard directly in your browser.


> **Important:** This is a portfolio case study built with simulated data. The findings and financial figures below describe the project dataset and dashboard only; they are not claims about a real pharmaceutical company.

---

## 1. The Business Problem

A pharmaceutical distributor or sales operation may record thousands of transactions across cities, branches, products, customers, and medical representatives. But raw sales records alone do not answer the questions management needs to make decisions:

- Which products and branches are generating profit, and where is margin being lost?
- Are expiry losses and product returns concentrated in particular branches?
- Did a city-level sales offer improve order value, or did sales simply change over time?
- Which medicines may need closer inventory planning over the next three months?
- Can management monitor these signals without manually reviewing spreadsheets?

The goal of this project was to build an end-to-end analytics workflow that answers these questions and presents the results in a decision-friendly dashboard.

## 2. Dataset at a Glance

The repository contains a simulated pharmaceutical transaction dataset with **2,430 raw records** and **16 fields**, covering a period intended to run from **November 2023 to October 2026**.

The fields include order ID, date, city, product, category, quantity, unit price, sales, cost, profit, customer type, medical representative, return flag, expiry loss, branch, and customer ID.

The data includes realistic data-quality issues for analysis practice, such as inconsistent city labels, invalid date values, missing fields, duplicate order IDs, and unusual product prices. The Python and SQL workflows apply cleaning and validation steps before analysis.

## 3. Analytical Approach

### A. Data Quality and Preparation

I built cleaning workflows in both Python and PostgreSQL to prepare transaction data for reliable analysis.

Key steps include:
- Standardising text fields and city labels.
- Converting dates and numeric columns to appropriate data types.
- Excluding invalid or out-of-range dates.
- Removing duplicate orders and unusual product-price records.
- Handling missing customer/branch attributes and unassigned medical representatives.
- Recalculating sales and profit from quantity, unit price, cost, and expiry loss rather than relying blindly on supplied totals.

### B. SQL Business Analysis

The SQL workflow uses PostgreSQL, CTEs, joins, window functions, ranking, conditional aggregation, and a dimensional model to investigate:

- Top-performing medicines and category contribution.
- City- and branch-level sales and profitability.
- Loss-making product/branch combinations.
- Expiry and return-related losses.
- Repeat customers, purchase gaps, and churn-risk indicators.
- Month-over-month trends, moving averages, and year-over-year comparisons.
- Medical representative performance.

### C. Promotion Evaluation — Karachi vs Lahore

The project evaluates a simulated Karachi offer launched on **1 May 2026**, using Lahore as a comparison group.

Rather than comparing raw city sales—which can be misleading when markets differ in size—the Python analysis uses a **Difference-in-Differences approach on log order value**. It calculates the estimated change between the pre- and post-offer periods in Karachi relative to the corresponding change in Lahore.

The dashboard reports an estimated order-value lift of approximately **32%**, with a **95% confidence interval of 2.4% to 70%** and **p = 0.032**.

**Interpretation:** The simulated analysis detects a positive, statistically significant association under this model. However, this is a quasi-experimental comparison, not a randomised controlled experiment. City selection, product mix, seasonality, and other factors are not fully controlled, so the result should not be presented as definitive proof that the offer caused the increase.

### D. Demand Forecasting

The Python pipeline forecasts monthly unit demand for the **top five medicines by quantity sold** over a three-month horizon.

It compares three candidate approaches:
- Linear regression with trend and seasonality features.
- Linear regression with trend only.
- Average demand over the latest 12 months.

Models are compared using rolling-origin backtesting across six three-month evaluation windows. The best-performing candidate for each product is selected using three-month aggregate WAPE. Forecast outputs include prediction ranges to communicate uncertainty.

The interactive dashboard highlights Panadol and Amoxil as examples. Forecasts are planning estimates, not guaranteed demand.

## 4. Key Findings from the Dashboard

The dashboard's all-branch summary reports the following simulated portfolio figures:

| KPI | Dashboard result |
|---|---:|
| Total sales | PKR 166.06 million |
| Total profit | PKR 36.74 million |
| Orders | 2,373 |
| Expiry loss | PKR 6.15 million |
| Approximate profit margin | 22.1% |

The dashboard also highlights a branch-level issue:

**Saddar branch — expiry and returns risk**
- Approximately **PKR 1.14 million** in combined expiry and return-related loss.
- Loss equal to approximately **19% of branch cost**.
- Return rate of approximately **19.2%**.
- Profit margin of approximately **1.0%**.
- The dashboard compares this with an approximately **0.5%–5.9%** expiry/return loss-to-cost range at other Karachi branches.

These figures flag Saddar as a priority for inventory and returns review in the simulated scenario.

## 5. Business Recommendations

Based on the patterns surfaced by the project, a manager could:

1. **Review Saddar inventory and returns:** investigate slow-moving stock, expiry exposure, return reasons, and replenishment practices before placing further orders.
2. **Use branch-level profitability, not sales alone:** a high-sales branch can still have weak margins after cost, expiry, and returns are considered.
3. **Validate promotion performance before scaling:** repeat the Karachi offer analysis with stronger controls, a longer observation window, and product/category-level checks.
4. **Use forecasts as planning support:** combine forecast ranges with current stock, lead times, expiry dates, and service-level targets before changing purchase quantities.
5. **Monitor a consistent KPI set:** track sales, profit, margin, returns, expiry loss, and demand trends together rather than relying on revenue alone.

## 6. Interactive Dashboard

The standalone HTML dashboard includes:
- KPI cards for sales, profit, order count, and expiry loss.
- Monthly sales and profit trends.
- Product profitability comparison.
- Karachi-versus-Lahore promotion analysis.
- Three-month Panadol and Amoxil demand forecast.
- Branch/city filters for All, Karachi, Lahore, and Islamabad.

[Open the Live Interactive Dashboard](https://htmlpreview.github.io/?https://github.com/shaikhurrehman72814-dev/Pakpharma-sales-profit-demand-intelligence/blob/main/PakPharma-Dashboard..html.html)  
[View the dashboard HTML source](./PakPharma-Dashboard..html.html)

The dashboard uses Chart.js from a CDN, so an internet connection is required when viewing it in a browser.

## 7. Repository Files

| File | What it contains |
|---|---|
| `PakPharma-Dashboard..html.html` | Interactive dashboard built with HTML, CSS, JavaScript, and Chart.js |
| `Pakpharma Dataset.xlsx.csv` | Simulated transaction-level dataset in CSV format |
| `Pakpharma_analysis.py.py` | Python cleaning, KPI analysis, statistical testing, forecasting, and chart generation |
| `Pakpharma_Queries.sql.sql` | PostgreSQL cleaning, modelling, and business analysis queries |
| `Pak Pharma_powerBi_Theme.json.json` | Custom Power BI theme for consistent report styling |

## 8. Run the Project

### View the dashboard
1. Download or clone this repository.
2. Open `PakPharma-Dashboard..html.html` in a modern browser.
3. Keep an internet connection available for the Chart.js library.

### Run the Python analysis

Install the required packages:

```bash
pip install pandas numpy matplotlib seaborn scipy scikit-learn
```

Run the script with the CSV file:

```bash
python Pakpharma_analysis.py.py --input "Pakpharma Dataset.xlsx.csv"
```

The script creates a `pakpharma_output/` folder containing cleaned data, KPI results, A/B test results, forecast outputs, backtesting results, and charts.

### Run the SQL analysis

The SQL script is written for PostgreSQL. Open it in pgAdmin or psql after creating/selecting a database. Check the CSV path in its `\copy` command and update it to the actual dataset filename and local path before importing.

## 9. Skills Demonstrated

**Data analysis:** data cleaning, exploratory analysis, KPI development, profitability analysis, business interpretation.

**SQL:** PostgreSQL, joins, CTEs, window functions, ranking, dimensional modelling.

**Python:** pandas, NumPy, SciPy, scikit-learn, statistical testing, forecasting, Matplotlib, Seaborn.

**Data visualisation:** interactive HTML dashboard, Chart.js, Power BI theme design.

**Business thinking:** translating analysis into operational recommendations, communicating uncertainty, and distinguishing correlation from causation.

---

## About the Analyst

**Abdul Rehman**  
Aspiring Data Analyst | SQL · Excel · Python · Power BI

This project is part of my data analytics portfolio and demonstrates my approach to solving business questions with data—from cleaning and analysis to insight communication and recommendations.
