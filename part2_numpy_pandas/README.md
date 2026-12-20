# Part 2 — NumPy & Pandas Data Wrangling

## Setup & How to Run
```bash
pip install -r requirements.txt
```
Open `part2_numpy_pandas.ipynb` in Google Colab or Jupyter and run **Runtime → Restart and run all**. This folder is fully self-contained (reads only from `data/`, writes four tidy CSVs to `exported_tables/`). Random seed is `42`.

## Design Decisions & Verified Parity Checks
- **Part 1 Parity Assertions:** Vectorised Pandas cleaning reproduces every Part 1 count identically (`30` duplicate prices, `7` unit-error rescales, `8` swapped high/low, `11` stale drops, **`4,300` clean price rows**; `501` exact dup posts, `12` blank timestamps, `975` near-dups, **`32,416` clean posts**, **`27,558` clean English posts**)—all verified via `assert`.
- **Complete Calendar Grid:** `8 coins × 546 days = 4,368` rows left-merged with `validate="one_to_one"`, making missing days explicit `NaN` rows so `ret_t = ln(close_t / close_{t-1})` never spans multi-day gaps (`4,233` valid returns; `11` moves with `|z| > 4`; average pairwise coin return correlation `0.4305`).
- **Trusted Sentiment Threshold (`>= 3` human English posts/day):** Balances noise reduction against altcoin coverage (`99.8%` on BTC and `98.2%` on ETH vs `47.1%` on LINK and `57.1%` on ADA).
- **No-Look-Ahead Assertions:** Three automated assertions verify exact 1-calendar-day shift spacing, `sent_lag1` equality to day `t-1`, and `ret_next` equality to day `t+1`.
- **Exported Tidy Tables (`exported_tables/`):**
  - `coins.csv`: `8` rows
  - `prices_daily.csv`: `4,300` rows (valid price days only, ISO dates + integer `day_no`)
  - `daily_sentiment.csv`: `4,245` rows (coin-days with `>= 1` human English post; 3-post rule applied downstream)
  - `posts_scored.csv`: `28,083` rows (exploded English post × mentioned coin rows; general-market posts excluded)
