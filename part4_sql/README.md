# Part 4 — SQL: Sentiment vs Price Questions & Management Summary

## Tools Used & Portability Note
- **Database Engine:** SQLite via Python's built-in `sqlite3` (used as the documented fallback to MySQL Workbench).
- **Portability:** Both `schema.sql` and `queries.sql` are written in **portable ANSI-style SQL** (only `INNER JOIN` and `LEFT JOIN`, integer `day_no + 1` for consecutive calendar days, no `RIGHT`/`FULL OUTER JOIN`, no `CORR()` or `SQRT()`, and no dialect-specific date functions), so they run on both MySQL 8+ and SQLite 3.25+.

## Order to Run Files
```bash
pip install -r requirements.txt
python3 run_sql_analysis.py
```
1. `schema.sql` drops and recreates `coins`, `prices_daily`, `daily_sentiment`, and `posts_scored` with primary keys, foreign keys to `coins(symbol)`, and non-reserved price column names (`open_price`, `high_price`, `low_price`, `close_price`).
2. `run_sql_analysis.py` (or `part4_sql_analysis.ipynb`) loads the four tidy CSVs from `data/` (prepared by cleaning raw prices/posts in Pandas, computing UTC `day_no`, and exporting valid prices, coin-day sentiment with `>= 1` human English post, and exploded coin-mention scored posts), verifies `SELECT COUNT(*)` and `PRAGMA foreign_key_check`, executes all 13 queries in `queries.sql`, and asserts exact SQL-vs-Pandas correlation parity.

## Summary for Management
Our SQL analysis of the 18-month CryptoWatch snapshot (`2025-01-01` to `2026-06-30`) shows that **social and news mood predominantly lags price rather than leading it**. Across `3,283` trusted coin-days, same-day sentiment correlates moderately with same-day returns (`r = +0.2417`), and late-day UTC posts (`12:00–23:59`) display a `0.138` sentiment gap between up-days (`+0.0367`) and down-days (`-0.1015`), compared with just `0.010` in early-day posts (`-0.0187` vs `-0.0289`). By contrast, today's sentiment has only a faint link to tomorrow's return (`r = +0.0481` across `3,286` coin-days). Splitting trusted days into five mood quintiles produces only an uneven spread from `-12.4 bps` (Q1) to `+21.2 bps` (Q5), dwarfed by crypto's typical daily swings.

The biggest data-quality caveat is automated spam: bot-like accounts inflate daily mood sharply on retail-heavy coins—especially DOGE (`+0.1214`), ADA (`+0.0624`), and SOL (`+0.0443`)—and leaving them in weakens the link. Key limits remain: the dataset is **synthetic**, per-coin samples are small, and results shift with cleaning thresholds. **Recommendation:** Use this tracker as a descriptive market-monitoring dashboard, not a standalone trading signal, and re-validate on real exchange and news feeds before live desk use.

## Real Query Outputs & SQL-vs-Pandas Cross-Check
```text
=== TABLE ROW COUNTS & FOREIGN KEY CHECK ===
  coins             :      8 rows (matches CSV)
  prices_daily      :  4,300 rows (matches CSV)
  daily_sentiment   :  4,245 rows (matches CSV)
  posts_scored      : 28,083 rows (matches CSV)
  Foreign key check : PASS (0 violations)

--- Q1_basic_where_order_limit: Basic SELECT with WHERE, ORDER BY, LIMIT, and column aliases: Top 10 highest-volume BTC days ---
coin   utc_date  closing_usd  volume_billion_usd
 BTC 2025-11-02     28200.21             1004.02
 BTC 2026-01-26     37196.80              385.97
 BTC 2025-03-02     45037.30              337.53
 BTC 2025-04-24     34007.50              311.39
 BTC 2025-10-01     30873.69              295.30
 BTC 2026-03-30     36714.26              290.14
 BTC 2025-01-05     56895.19              285.48
 BTC 2025-09-08     27853.32              284.30
 BTC 2026-01-15     40719.58              264.48
 BTC 2025-10-20     37288.58              242.74

--- Q2_basic_distinct: Basic SELECT DISTINCT: Distinct post sources and distinct coin categories ---
coin_category post_source
     Exchange        news
     Exchange      reddit
     Exchange    telegram
     Exchange     twitter
       Layer1        news
       Layer1      reddit
       Layer1    telegram
       Layer1     twitter
         Meme        news
         Meme      reddit
         Meme    telegram
         Meme     twitter
       Oracle        news
       Oracle      reddit
       Oracle    telegram
       Oracle     twitter
     Payments        news
     Payments      reddit
     Payments    telegram
     Payments     twitter

--- Q3_groupby_source: GROUP BY + aggregates: Post volume, bot share %, and mean sentiment by source ---
  source  total_coin_mentions  bot_mentions  bot_share_pct  human_mean_compound  bot_mean_compound
 twitter                12917          1771          13.71              -0.0272             0.6963
  reddit                 6156            72           1.17              -0.0292            -0.0859
telegram                 5328          1630          30.59              -0.0365             0.7274
    news                 3682            41           1.11              -0.0179            -0.0711

--- Q4_groupby_having: GROUP BY + HAVING: Coins with at least 350 trusted human-sentiment days (>=3 posts/day) ---
symbol coin_name  trusted_days  avg_human_posts_per_day  mean_trusted_sentiment
   BTC   Bitcoin           545                    12.30                 -0.0065
   ETH  Ethereum           536                     8.02                 -0.0443
   SOL    Solana           473                     5.99                 -0.0242
  DOGE  Dogecoin           465                     6.16                 -0.0307
   XRP       XRP           458                     5.51                 -0.0330

--- Q5_inner_join: INNER JOIN: Coin-days having BOTH a valid price and trusted sentiment (modelling intersection) ---
symbol  valid_price_and_trusted_sent_days  avg_close_usd  avg_trusted_sentiment
   BTC                                537       38795.94                -0.0066
   ETH                                528        3011.07                -0.0447
   SOL                                463         155.76                -0.0246
  DOGE                                460           0.16                -0.0297
   XRP                                454           0.39                -0.0335
   BNB                                338         783.62                -0.0263
   ADA                                306           0.27                -0.0468
  LINK                                251          18.71                -0.0203

--- Q6_left_join: LEFT JOIN: All valid price days with optional daily sentiment to audit missing sentiment coverage ---
symbol  valid_price_days  days_with_zero_human_posts  days_with_trusted_sentiment  trusted_coverage_pct
   BTC               538                           0                          537                  99.8
   ETH               538                           0                          528                  98.1
   SOL               535                           7                          463                  86.5
  DOGE               538                           8                          460                  85.5
   XRP               542                          10                          454                  83.8
   BNB               537                          23                          338                  62.9
   ADA               535                          31                          306                  57.2
  LINK               537                          40                          251                  46.7

--- Q7_cte_lag_worst_drops: CTE + LAG() window function: Ten worst consecutive one-day price falls (guarded by day_no - prev_day_no = 1) ---
symbol trade_date  prev_close_usd  close_usd  log_return_pct
  DOGE 2025-11-16          0.1471     0.1196          -20.70
  DOGE 2025-11-02          0.1180     0.0963          -20.33
   XRP 2025-11-02          0.2203     0.1870          -16.43
  DOGE 2025-10-29          0.1468     0.1253          -15.84
  LINK 2026-05-20         24.3889    20.8552          -15.65
   XRP 2025-10-31          0.2504     0.2170          -14.31
   XRP 2025-11-03          0.1870     0.1623          -14.14
   ADA 2025-11-01          0.2306     0.2006          -13.96
  DOGE 2026-04-09          0.2139     0.1862          -13.89
  DOGE 2026-06-26          0.1594     0.1395          -13.32

--- Q8_cte_moving_avg_selloff: CTE + Moving AVG() OVER (... ROWS BETWEEN ...): 7-day moving average of BTC sentiment around Late-Oct 2025 sell-off ---
trade_date  n_posts  daily_sentiment  sent_ma7
2025-10-15       14           0.0497   -0.0983
2025-10-16        9           0.3135   -0.0368
2025-10-17       20           0.1600    0.0173
2025-10-18        8          -0.0990    0.0289
2025-10-19        5           0.0993    0.0642
2025-10-20       15           0.2505    0.1170
2025-10-21       21           0.1135    0.1268
2025-10-22       11          -0.0432    0.1135
2025-10-23       13          -0.2807    0.0286
2025-10-24       10          -0.1613   -0.0173
2025-10-25        7          -0.2423   -0.0378
2025-10-26       14          -0.2426   -0.0866
2025-10-27        8           0.0089   -0.1211
2025-10-28       12          -0.1711   -0.1618
2025-10-29        7          -0.1439   -0.1761
2025-10-30       12          -0.0396   -0.1417
2025-10-31       16          -0.3366   -0.1667
2025-11-01        3          -0.3571   -0.1831
2025-11-02       15          -0.3590   -0.1998
2025-11-03       11          -0.1598   -0.2239
2025-11-04       19          -0.1195   -0.2165
2025-11-05       12           0.1438   -0.1754

--- Q9_cte_row_number_top2: CTE + ROW_NUMBER() window function: Two most positive trusted-sentiment days per coin ---
symbol  rank_in_coin trade_date  n_posts  avg_sentiment
   ADA             1 2025-09-10        4         0.5539
   ADA             2 2026-03-26        5         0.5383
   BNB             1 2026-06-18        3         0.5503
   BNB             2 2025-05-24        3         0.5321
   BTC             1 2026-01-04       12         0.4726
   BTC             2 2026-03-27        6         0.4613
  DOGE             1 2026-06-02        4         0.6086
  DOGE             2 2025-07-02        4         0.5551
   ETH             1 2025-09-15        7         0.5546
   ETH             2 2026-06-02       10         0.4756
  LINK             1 2025-01-24        3         0.6284
  LINK             2 2025-11-14        3         0.5893
   SOL             1 2025-12-29        3         0.6071
   SOL             2 2026-05-10        3         0.5417
   XRP             1 2025-11-11        3         0.5571
   XRP             2 2025-01-15        3         0.5476

--- Q10_central_quintiles: Central Query 1 (CTE + day_no + 1 join + NTILE(5)): Trusted sentiment quintiles vs next-day log return in bps and up-day share ---
 sent_quintile  n_days  mean_sentiment  avg_next_ret_bps  up_day_share_pct
             1     658         -0.3552            -12.43             48.48
             2     657         -0.1579            -44.02             43.68
             3     657         -0.0259             -4.51             49.47
             4     657          0.1025             41.84             56.16
             5     657          0.2951             21.23             52.97

--- Q11_central_corr_ingredients: Central Query 2: Correlation ingredients (averages of x, y, xy, x^2, y^2) for lead (k=+1) and same-day (k=0) links ---
relation    n    mean_x    mean_y  mean_xy  mean_x2  mean_y2
lead_k+1 3286 -0.028377  0.000042 0.000375 0.054265 0.001140
 same_k0 3283 -0.028090 -0.000259 0.002016 0.054220 0.001293

--- Q12_extra_bot_impact: Extra Question 1: Bot impact per coin (human-only vs all-posts mean daily sentiment) ---
symbol  coin_days  human_only_mean  all_posts_mean  bot_inflation_delta
  DOGE        538          -0.0291          0.0923               0.1214
   ADA        514          -0.0474          0.0150               0.0624
   SOL        539          -0.0240          0.0203               0.0443
   BNB        520          -0.0242         -0.0236               0.0006
   BTC        546          -0.0065         -0.0061               0.0004
  LINK        506          -0.0156         -0.0157              -0.0001
   XRP        536          -0.0371         -0.0376              -0.0004
   ETH        546          -0.0450         -0.0462              -0.0012

--- Q13_extra_early_vs_late_updown: Extra Question 2: Early (UTC 00-11) vs Late (UTC 12-23) human sentiment on same-day Up vs Down days ---
         day_half       day_dir  coin_half_days  mean_sentiment
Early (UTC 00-11) Down/Flat Day            1704         -0.0289
Early (UTC 00-11)        Up Day            1768         -0.0187
 Late (UTC 12-23) Down/Flat Day            1908         -0.1015
 Late (UTC 12-23)        Up Day            1950          0.0367

=== SQL vs PANDAS CROSS-CHECK ===
Lead (k=+1)     -> SQL: n=3286, r=+0.048134 | Pandas: n=3286, r=+0.048134
Same-Day (k=0)  -> SQL: n=3283, r=+0.241699 | Pandas: n=3283, r=+0.241699
PASS: SQL and Pandas row counts and correlations match to 9+ decimal places!
```
