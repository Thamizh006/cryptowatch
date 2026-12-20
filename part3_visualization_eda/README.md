# Part 3 — Visualisation, EDA & Business Thinking

## Setup & How to Run
```bash
pip install -r requirements.txt
```
Open `part3_visualization_eda.ipynb` in Google Colab or Jupyter and run **Runtime → Restart and run all**. This folder is self-contained (rebuilds the `4,368`-row coin × day panel directly from `data/` and saves 8 charts in `charts/`). Full chart interpretations, uncertainty explanations, and the Business Memo also live in Markdown cells inside `part3_visualization_eda.ipynb`.

## Key Numerical Findings (Synthetic Data, Seed 42)
- **Modelling Rows:** `3,237 / 4,368` (`74.1%`) with trusted sentiment, today's return, and tomorrow's return (`3,286` rows for pooled `k = +1` lead correlation).
- **Lead vs Lag (`k = -7 … +7`):** Peak correlation is at **`k = -1` (`r = +0.2786`)** and **`k = 0` (`r = +0.2417`)**. Next-day lead (`k = +1`) is **`r = +0.0481`**—about one-fifth the same-day link. Mood predominantly **lags** price.
- **Time of Day:** Late-day posts (`UTC 12–23`) correlate `+0.2614` with same-day return vs just `+0.0359` for early-day posts (`UTC 00–11`), showing intraday price reaction rather than morning prediction.
- **Uncertainty:** Date-cluster bootstrap 95% CI (`B = 2,000`, `default_rng(42)`): **`[+0.0089, +0.0871]`** (`SE = 0.0194`); within-coin permutation `p = 0.0025`. **7 of 8 individual coins' 95% CIs cross zero** (only BTC `[+0.0593, +0.2199]` excludes zero).
- **Outliers & Skew:** `112` IQR return outliers (`2.65%`) are **kept** as genuine fat-tailed market days. Return skew = `-0.2542`; trusted sentiment skew = `-0.0237`.

## Sensitivity Analysis Table
| Variant | N (Lead) | Lead Corr (`k = +1`) | Same-Day Corr (`k = 0`) |
|---|---:|---:|---:|
| Baseline (Extended Lexicon, Human, >=3) | 3,286 | +0.0481 | +0.2417 |
| Starter Lexicon (Human, >=3) | 3,286 | +0.0495 | +0.2221 |
| Bots Kept (Extended Lexicon, >=3) | 3,354 | +0.0365 | +0.1937 |
| Lower Threshold (Human, >=1) | 4,116 | +0.0446 | +0.2064 |
| Higher Threshold (Human, >=5) | 2,182 | +0.0741 | +0.2862 |

## Business Memo to the Head of Research
**To:** Head of Research | **From:** Junior Analyst, CryptoWatch Desk | **Subject:** Does Social/News Mood Lead or Lag Coin Returns?

In this 18-month synthetic snapshot (`2025-01-01` to `2026-06-30`, 8 coins, `3,286` trusted coin-days), social and news mood **overwhelmingly lags price rather than leading it**. Today's trusted sentiment correlates strongly with yesterday's return (`k = -1`, `r = +0.2786`) and today's return (`k = 0`, `r = +0.2417`), with late-day UTC posts driving the same-day link (`+0.2614` vs `+0.0359` early). By contrast, today's mood has only a very small correlation with tomorrow's return (`k = +1`, `r = +0.0481`; date-cluster 95% CI `[+0.0089, +0.0871]`, permutation `p = 0.0025`).

The desk **can** conclude that filtering bot-like accounts (`11.6%` of clean posts, average score `+0.658` vs `-0.028` for humans) and extending the lexicon to crypto slang meaningfully improve measurement quality. However, the desk **cannot** conclude that sentiment provides a tradable edge: correlation is not causation, seven of eight coins have per-coin 95% CIs crossing zero, testing multiple coins and lags inflates false-discovery risk, the 90-day rolling lead correlation swings across zero (`-0.036` to `+0.109`), and all figures come from **synthetic data** rather than real markets.

**Next step:** Before building any live trading signal, validate this pipeline on real historical exchange and news feeds with strict out-of-sample walk-forward testing and transaction-cost modelling.

**How Look-Ahead Bias Was Avoided:** All timestamps were aligned to UTC calendar days, returns were computed strictly across consecutive calendar days on a complete `8 × 546` grid so gaps never create multi-day returns, and every lagged feature (`sent_lag1`, `sent_roll7`, `vol_30d`) was constructed exclusively from information available at or before day `t`'s close, verified by automated shift assertions.
