"""
PakPharma - Sales, Profit & Demand Intelligence
Python pipeline  |  Skills: 3 (Statistics / A-B test), 4 (Data cleaning),
                            6 (Automation + charts), 9 (Demand forecasting)

Run:   pip install pandas numpy matplotlib seaborn scipy scikit-learn
       python pakpharma_analysis.py --input PakPharma_Sales_Dataset.csv
Output: ./pakpharma_output/  (clean CSV, KPI table, A/B test result, forecast CSV, charts)
"""
import argparse
from pathlib import Path

import matplotlib
matplotlib.use("Agg")                       # headless: charts are saved as PNG files
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd
import seaborn as sns
from scipy import stats
from sklearn.linear_model import LinearRegression

# ------------------------------- CONFIG ---------------------------------
DATE_MIN, DATE_MAX = "2023-11-01", "2026-10-31"
OFFER_DATE = pd.Timestamp("2026-05-01")     # Karachi offer launch (A/B test)
RANK_BY, TOP_N, HORIZON = "Quantity", 5, 3     # top 5 medicines by units sold
NAVY, RED, GREY = "#1F2A44", "#C0392B", "#9AA3B2"
sns.set_theme(style="whitegrid", font="DejaVu Sans")


# ============== SKILL 4: DATA WRANGLING & CLEANING =======================
def clean(path: str):
    raw = pd.read_csv(path, dtype=str)                       # read everything as text first
    rep = {"raw_rows": len(raw)}
    df = raw.apply(lambda c: c.str.strip())                  # 1. trim whitespace

    df["City"] = df["City"].str.title()                      # 2. 'KARACHI ' -> 'Karachi'
    rep["city_labels_fixed"] = int((raw["City"] != df["City"]).sum())

    for c in ["Quantity", "Unit_Price", "Cost", "Expiry_Loss"]:   # 3. numeric types
        df[c] = pd.to_numeric(df[c], errors="coerce")

    df["Date"] = pd.to_datetime(df["Date"], format="%Y-%m-%d", errors="coerce")   # 4. impossible dates -> NaT
    bad_date = df["Date"].isna() | ~df["Date"].between(DATE_MIN, DATE_MAX)       #    + future / 1970 dates
    rep["bad_dates_removed"] = int(bad_date.sum())
    df = df[~bad_date]

    before = len(df)                                         # 5. duplicate orders
    df = df.drop_duplicates(subset="OrderID", keep="first")
    rep["duplicates_removed"] = before - len(df)

    med = df.groupby("Product_Name")["Unit_Price"].transform("median")   # 6. outlier prices vs product median
    out = ~df["Unit_Price"].between(0.5 * med, 2 * med)
    rep["price_outliers_removed"] = int(out.sum())
    df = df[~out].copy()

    for c in ["Customer_Type", "Branch"]:                    # 7. missing values -> fill from the same customer
        mode = df.groupby("Customer_ID")[c].transform(lambda s: s.mode().iat[0] if s.notna().any() else np.nan)
        rep[f"missing_{c}_filled"] = int(df[c].isna().sum())
        df[c] = df[c].fillna(mode)
    rep["missing_rep_set_unassigned"] = int(df["Medical_Rep_Name"].isna().sum())
    df["Medical_Rep_Name"] = df["Medical_Rep_Name"].fillna("Unassigned")

    df["Total_Sales"] = (df["Quantity"] * df["Unit_Price"]).round(2)          # 8. recompute, never trust
    df["Profit"] = (df["Total_Sales"] - df["Cost"] - df["Expiry_Loss"]).round(2)
    df["Is_Returned"] = (df["Return_Flag"] == "Yes").astype(int)
    df["Month"] = df["Date"].dt.to_period("M").dt.to_timestamp()
    rep["clean_rows"] = len(df)
    return df.sort_values("Date").reset_index(drop=True), pd.Series(rep, name="count")


# ================== KPIs + CHARTS (SKILLS 6 / EXPLORATORY) ================
def kpis(df):
    return pd.Series({
        "Total Sales (PKR)": df["Total_Sales"].sum(), "Total Profit (PKR)": df["Profit"].sum(),
        "Profit Margin %": 100 * df["Profit"].sum() / df["Total_Sales"].sum(),
        "Total Orders": len(df), "Return Rate %": 100 * df["Is_Returned"].mean(),
        "Expiry Loss (PKR)": df["Expiry_Loss"].sum()}).round(1)


def make_charts(df, out: Path):
    ch = out / "charts"; ch.mkdir(exist_ok=True)

    m = df.groupby("Month")[["Total_Sales", "Profit"]].sum() / 1e6          # 1. monthly trend
    fig, ax = plt.subplots(figsize=(10, 4.5))
    ax.plot(m.index, m["Total_Sales"], color=NAVY, lw=2, label="Sales")
    ax.plot(m.index, m["Total_Sales"].rolling(3).mean(), color=RED, ls="--", label="3-month average")
    ax.plot(m.index, m["Profit"], color="#2E8B57", lw=2, label="Profit")
    ax.set(title="Monthly Sales & Profit (PKR million)", ylabel="PKR million"); ax.legend()
    fig.tight_layout(); fig.savefig(ch / "1_monthly_trend.png", dpi=150); plt.close(fig)

    p = df.groupby("Product_Name")["Profit"].sum().nlargest(10).sort_values() / 1e6   # 2. top 10 products
    fig, ax = plt.subplots(figsize=(8, 5)); ax.barh(p.index, p.values, color=NAVY)
    ax.set(title="Top 10 Medicines by Profit (PKR million)"); fig.tight_layout()
    fig.savefig(ch / "2_top10_products.png", dpi=150); plt.close(fig)

    b = df.groupby(["City", "Branch"])[["Profit", "Total_Sales"]].sum()               # 3. branch margin
    b["Margin %"] = 100 * b["Profit"] / b["Total_Sales"]
    b = b.reset_index().sort_values("Margin %")
    fig, ax = plt.subplots(figsize=(8, 4.5))
    ax.barh(b["Branch"] + " (" + b["City"] + ")", b["Margin %"],
            color=[RED if x == "Saddar" else NAVY for x in b["Branch"]])
    ax.set(title="Profit Margin % by Branch - Saddar is the problem", xlabel="Margin %"); fig.tight_layout()
    fig.savefig(ch / "3_branch_margin.png", dpi=150); plt.close(fig)

    r = df[df["Medical_Rep_Name"] != "Unassigned"].groupby("Medical_Rep_Name")["Profit"].sum().sort_values() / 1e6   # 4. reps
    fig, ax = plt.subplots(figsize=(8, 4.5)); ax.barh(r.index, r.values, color=[RED if i == 0 else NAVY for i in range(len(r))])
    ax.set(title="Medical Rep Performance - Profit (PKR million)"); fig.tight_layout()
    fig.savefig(ch / "4_rep_profit.png", dpi=150); plt.close(fig)

    s = df.pivot_table(index="Category", columns=df["Date"].dt.month, values="Quantity", aggfunc="sum")   # 5. seasonality
    s = s.div(s.mean(axis=1), axis=0)                                           # 1.0 = average month
    fig, ax = plt.subplots(figsize=(10, 3.8))
    sns.heatmap(s, cmap="RdYlBu_r", center=1, annot=True, fmt=".1f", cbar_kws={"label": "Demand index (1 = avg month)"}, ax=ax)
    ax.set(title="Seasonality: Winter cough & cold, Summer antibiotics", xlabel="Month (1=Jan)", ylabel="")
    fig.tight_layout(); fig.savefig(ch / "5_seasonality_heatmap.png", dpi=150); plt.close(fig)


# ================ SKILL 3: HYPOTHESIS TESTING / A-B TEST ===================
def ab_test(df, out: Path):
    """Did the Karachi offer (from 2026-05-01) increase sales vs Lahore (control)?
    Karachi and Lahore are different sized markets, so a plain K-vs-L comparison is misleading.
    We use Difference-in-Differences on log(order value): (K_post - K_pre) - (L_post - L_pre)."""
    d = df[df["City"].isin(["Karachi", "Lahore"])].copy()
    d["post"] = d["Date"] >= OFFER_DATE
    d["lv"] = np.log(d["Total_Sales"])
    g = {(c, p): x["lv"].to_numpy() for (c, p), x in d.groupby(["City", "post"])}
    kp, kq, lp, lq = g[("Karachi", False)], g[("Karachi", True)], g[("Lahore", False)], g[("Lahore", True)]

    did = (kq.mean() - kp.mean()) - (lq.mean() - lp.mean())
    se = np.sqrt(sum(a.var(ddof=1) / len(a) for a in (kp, kq, lp, lq)))
    dof = sum(len(a) for a in (kp, kq, lp, lq)) - 4
    p_did = 2 * stats.t.sf(abs(did / se), dof)
    ci = (np.exp(did - 1.96 * se) - 1, np.exp(did + 1.96 * se) - 1)
    t_k, p_k = stats.ttest_ind(kq, kp, equal_var=False)                       # Karachi before vs after
    u_k, p_u = stats.mannwhitneyu(np.exp(kq), np.exp(kp), alternative="greater")   # non-parametric check
    mean_order = d.groupby(["City", "post"])["Total_Sales"].mean().round(0)

    alpha = 0.05
    verdict = ("REJECT H0: the Karachi offer increased order value vs the Lahore control."
               if p_did < alpha and did > 0 else
               "FAIL TO REJECT H0: no statistically significant lift detected (could be noise or too short a window).")
    txt = f"""A/B TEST (Difference-in-Differences) - Karachi offer vs Lahore control
H0: offer has no effect on order value | H1: offer increases order value | alpha = {alpha}
Orders: Karachi pre={len(kp)} post={len(kq)} | Lahore pre={len(lp)} post={len(lq)}
Average order value (PKR):\n{mean_order.to_string()}
DiD effect (log scale) = {did:.4f}  -> estimated lift = {100*(np.exp(did)-1):.1f}%  (95% CI {100*ci[0]:.1f}% to {100*ci[1]:.1f}%)
DiD t-test p-value      = {p_did:.4f}  (two-sided)
Karachi pre vs post: Welch t-test p = {p_k:.4f} | Mann-Whitney (post > pre) p = {p_u:.4f}
CONCLUSION: {verdict}
Caveat: Karachi was not randomly chosen, so this is a quasi-experiment; product mix and seasonality are not controlled."""
    (out / "ab_test_result.txt").write_text(txt)

    m = d.groupby(["Month", "City"])["Total_Sales"].sum().unstack() / 1e6        # chart
    fig, ax = plt.subplots(figsize=(10, 4.5))
    ax.plot(m.index, m["Karachi"], color=NAVY, lw=2, label="Karachi (offer)")
    ax.plot(m.index, m["Lahore"], color=GREY, lw=2, label="Lahore (control)")
    ax.axvline(OFFER_DATE, color=RED, ls="--"); ax.text(OFFER_DATE, ax.get_ylim()[1] * 0.95, " Offer launch", color=RED)
    ax.set(title="Karachi vs Lahore Monthly Sales (PKR million)"); ax.legend(loc="upper left")
    fig.tight_layout(); fig.savefig(out / "charts" / "6_ab_test.png", dpi=150); plt.close(fig)
    return txt


# ============= SKILL 9: PREDICTIVE MODELING - 3-MONTH FORECAST =============
def features(idx, t0=0):
    """Trend + yearly seasonality (1 sine/cosine pair) as regression inputs."""
    t = np.arange(t0, t0 + len(idx))
    m = np.asarray(idx.month)
    return np.column_stack([t, np.sin(2 * np.pi * m / 12), np.cos(2 * np.pi * m / 12)])


def candidate_models(X):
    """Champion-challenger: every product is forecast by several models; the best backtest wins.
    Each model: (y_history, n_history) -> predictions for the next HORIZON months."""
    H = HORIZON
    return {
        "Linear Regression (trend + seasonality)":
            lambda y, n: np.maximum(LinearRegression().fit(X[:n], y).predict(X[n:n + H]), 0),
        "Linear Regression (trend only)":
            lambda y, n: np.maximum(LinearRegression().fit(X[:n, :1], y).predict(X[n:n + H, :1]), 0),
        "Average of last 12 months":
            lambda y, n: np.repeat(y[-12:].mean(), H),
    }


def forecast(df, out: Path):
    top = df.groupby("Product_Name")[RANK_BY].sum().nlargest(TOP_N).index.tolist()
    full = pd.date_range(df["Month"].min(), df["Month"].max(), freq="MS")
    units = (df.pivot_table(index="Month", columns="Product_Name", values="Quantity", aggfunc="sum")
               .reindex(full).fillna(0)[top])                                   # monthly units, 0 if no orders
    future = pd.date_range(full[-1] + pd.offsets.MonthBegin(), periods=HORIZON, freq="MS")
    X = features(full.append(future))
    models = candidate_models(X)
    folds = range(18, len(full) - HORIZON + 1, HORIZON)       # rolling-origin backtest: 6 folds of 3 months

    rows, board = [], []
    fig, axes = plt.subplots(TOP_N, 1, figsize=(10, 3 * TOP_N), sharex=True)
    for ax, prod in zip(np.atleast_1d(axes), top):
        y = units[prod].to_numpy(float)
        score, errs = {}, {}
        for name, fn in models.items():                       # backtest every model
            tot_err = tot_act = 0.0; e = []
            for cut in folds:
                p, a = fn(y[:cut], cut), y[cut:cut + HORIZON]
                tot_err += abs(a.sum() - p.sum()); tot_act += a.sum(); e += list(a - p)
            score[name] = 100 * tot_err / tot_act             # WAPE on 3-month demand totals
            errs[name] = np.array(e)
            board.append({"Product": prod, "Model": name, "WAPE_3m_total_%": round(score[name], 1)})
        champ = min(score, key=score.get)
        sigma = errs[champ].std(ddof=1)                       # out-of-sample monthly error -> 95% band
        fc = models[champ](y, len(full))
        for d, v in zip(future, fc):
            rows.append({"Product": prod, "Month": d.strftime("%Y-%m"), "Forecast_Units": int(round(v)),
                         "Lower_95": int(max(v - 1.96 * sigma, 0)), "Upper_95": int(v + 1.96 * sigma),
                         "Model_Used": champ, "Backtest_WAPE_%": round(score[champ], 1)})
        ax.plot(full, y, color=NAVY, lw=1.6, label="Actual units")
        ax.plot(future, fc, color=RED, lw=2.2, marker="o", label="Forecast")
        ax.fill_between(future, np.maximum(fc - 1.96 * sigma, 0), fc + 1.96 * sigma, color=RED, alpha=0.15)
        ax.set_title(f"{prod}  |  model: {champ}  |  backtest WAPE {score[champ]:.0f}%", loc="left", fontsize=9, fontweight="bold")
    np.atleast_1d(axes)[0].legend(loc="upper left", ncol=2, fontsize=8)
    fig.suptitle(f"3-Month Demand Forecast (units) - Top {TOP_N} Medicines by {RANK_BY}", fontweight="bold")
    fig.tight_layout(); fig.savefig(out / "charts" / "7_demand_forecast.png", dpi=150); plt.close(fig)
    fc_df, bt = pd.DataFrame(rows), pd.DataFrame(board)
    fc_df.to_csv(out / "forecast_next3m.csv", index=False); bt.to_csv(out / "forecast_backtest.csv", index=False)
    return fc_df, bt


# =================================== MAIN ==================================
def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--input", default="PakPharma_Sales_Dataset.csv")
    ap.add_argument("--out", default="pakpharma_output")
    a = ap.parse_args()
    out = Path(a.out); (out / "charts").mkdir(parents=True, exist_ok=True)

    df, report = clean(a.input)
    df.drop(columns=["Month"]).to_csv(out / "PakPharma_Clean.csv", index=False)
    report.to_csv(out / "cleaning_report.csv")
    print("\n== CLEANING REPORT ==\n", report.to_string())

    k = kpis(df); k.to_csv(out / "kpis.csv", header=["value"])
    print("\n== KPIs ==\n", k.to_string())

    make_charts(df, out)
    print("\n" + ab_test(df, out))
    fc, bt = forecast(df, out)
    print("\n== MODEL BACKTEST (rolling, 3-month demand totals; lower WAPE = better) ==\n", bt.to_string(index=False))
    print("\n== FORECAST ==\n", fc.to_string(index=False))
    print(f"\nDone. Files saved in: {out.resolve()}")


if __name__ == "__main__":
    main()
