-- CryptoWatch Part 4: Portable ANSI SQL Queries (13 queries)
-- Compatible with MySQL 8+ and SQLite 3.25+
-- Rules: Only INNER/LEFT joins, integer day_no + 1, no CORR()/SQRT(), no dialect-specific date functions.

-- ============================================================
-- Q1_basic_where_order_limit: Basic SELECT with WHERE, ORDER BY, LIMIT, and column aliases: Top 10 highest-volume BTC days
-- ============================================================
SELECT
    symbol AS coin,
    trade_date AS utc_date,
    ROUND(close_price, 2) AS closing_usd,
    ROUND(volume_usd / 1000000000.0, 2) AS volume_billion_usd
FROM prices_daily
WHERE symbol = 'BTC' AND volume_usd IS NOT NULL
ORDER BY volume_usd DESC
LIMIT 10;

-- ============================================================
-- Q2_basic_distinct: Basic SELECT DISTINCT: Distinct post sources and distinct coin categories
-- ============================================================
SELECT DISTINCT
    c.category AS coin_category,
    p.source AS post_source
FROM posts_scored AS p
INNER JOIN coins AS c ON p.symbol = c.symbol
ORDER BY c.category, p.source;

-- ============================================================
-- Q3_groupby_source: GROUP BY + aggregates: Post volume, bot share %, and mean sentiment by source
-- ============================================================
SELECT
    source,
    COUNT(*) AS total_coin_mentions,
    SUM(is_bot) AS bot_mentions,
    ROUND(100.0 * SUM(is_bot) / COUNT(*), 2) AS bot_share_pct,
    ROUND(AVG(CASE WHEN is_bot = 0 THEN compound END), 4) AS human_mean_compound,
    ROUND(AVG(CASE WHEN is_bot = 1 THEN compound END), 4) AS bot_mean_compound
FROM posts_scored
GROUP BY source
ORDER BY total_coin_mentions DESC;

-- ============================================================
-- Q4_groupby_having: GROUP BY + HAVING: Coins with at least 350 trusted human-sentiment days (>=3 posts/day)
-- ============================================================
SELECT
    ds.symbol,
    c.name AS coin_name,
    COUNT(*) AS trusted_days,
    ROUND(AVG(ds.n_posts), 2) AS avg_human_posts_per_day,
    ROUND(AVG(ds.avg_score), 4) AS mean_trusted_sentiment
FROM daily_sentiment AS ds
INNER JOIN coins AS c ON ds.symbol = c.symbol
WHERE ds.n_posts >= 3
GROUP BY ds.symbol, c.name
HAVING COUNT(*) >= 350
ORDER BY trusted_days DESC;

-- ============================================================
-- Q5_inner_join: INNER JOIN: Coin-days having BOTH a valid price and trusted sentiment (modelling intersection)
-- ============================================================
-- Justification: INNER JOIN is required because we only want coin-days where BOTH a valid closing price
-- AND trusted sentiment (>=3 human posts) exist; a LEFT JOIN would retain untraded or unmentioned rows with NULLs.
SELECT
    p.symbol,
    COUNT(*) AS valid_price_and_trusted_sent_days,
    ROUND(AVG(p.close_price), 2) AS avg_close_usd,
    ROUND(AVG(ds.avg_score), 4) AS avg_trusted_sentiment
FROM prices_daily AS p
INNER JOIN daily_sentiment AS ds
    ON p.symbol = ds.symbol AND p.day_no = ds.day_no
WHERE ds.n_posts >= 3
GROUP BY p.symbol
ORDER BY valid_price_and_trusted_sent_days DESC;

-- ============================================================
-- Q6_left_join: LEFT JOIN: All valid price days with optional daily sentiment to audit missing sentiment coverage
-- ============================================================
-- Justification: LEFT JOIN is required so every valid price row is preserved even when no human English post
-- mentioned that coin that day; an INNER JOIN would silently hide zero-post days and understate missing coverage.
SELECT
    p.symbol,
    COUNT(*) AS valid_price_days,
    SUM(CASE WHEN ds.n_posts IS NULL THEN 1 ELSE 0 END) AS days_with_zero_human_posts,
    SUM(CASE WHEN ds.n_posts >= 3 THEN 1 ELSE 0 END) AS days_with_trusted_sentiment,
    ROUND(100.0 * SUM(CASE WHEN ds.n_posts >= 3 THEN 1 ELSE 0 END) / COUNT(*), 1) AS trusted_coverage_pct
FROM prices_daily AS p
LEFT JOIN daily_sentiment AS ds
    ON p.symbol = ds.symbol AND p.day_no = ds.day_no
GROUP BY p.symbol
ORDER BY trusted_coverage_pct DESC;

-- ============================================================
-- Q7_cte_lag_worst_drops: CTE + LAG() window function: Ten worst consecutive one-day price falls (guarded by day_no - prev_day_no = 1)
-- ============================================================
WITH daily_returns AS (
    SELECT
        symbol,
        trade_date,
        day_no,
        close_price,
        LAG(day_no) OVER (PARTITION BY symbol ORDER BY day_no) AS prev_day_no,
        LAG(close_price) OVER (PARTITION BY symbol ORDER BY day_no) AS prev_close
    FROM prices_daily
)
SELECT
    symbol,
    trade_date,
    ROUND(prev_close, 4) AS prev_close_usd,
    ROUND(close_price, 4) AS close_usd,
    ROUND(100.0 * LN(close_price / prev_close), 2) AS log_return_pct
FROM daily_returns
WHERE prev_day_no IS NOT NULL
  AND (day_no - prev_day_no) = 1
ORDER BY log_return_pct ASC
LIMIT 10;

-- ============================================================
-- Q8_cte_moving_avg_selloff: CTE + Moving AVG() OVER (... ROWS BETWEEN ...): 7-day moving average of BTC sentiment around Late-Oct 2025 sell-off
-- ============================================================
WITH btc_sent AS (
    SELECT
        trade_date,
        day_no,
        n_posts,
        avg_score,
        AVG(avg_score) OVER (
            ORDER BY day_no
            ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
        ) AS ma7_sentiment
    FROM daily_sentiment
    WHERE symbol = 'BTC' AND n_posts >= 3
)
SELECT
    trade_date,
    n_posts,
    ROUND(avg_score, 4) AS daily_sentiment,
    ROUND(ma7_sentiment, 4) AS sent_ma7
FROM btc_sent
WHERE trade_date >= '2025-10-15' AND trade_date <= '2025-11-05'
ORDER BY trade_date;

-- ============================================================
-- Q9_cte_row_number_top2: CTE + ROW_NUMBER() window function: Two most positive trusted-sentiment days per coin
-- ============================================================
WITH ranked_days AS (
    SELECT
        symbol,
        trade_date,
        n_posts,
        avg_score,
        ROW_NUMBER() OVER (
            PARTITION BY symbol
            ORDER BY avg_score DESC, n_posts DESC, trade_date ASC
        ) AS rn
    FROM daily_sentiment
    WHERE n_posts >= 3
)
SELECT
    symbol,
    rn AS rank_in_coin,
    trade_date,
    n_posts,
    ROUND(avg_score, 4) AS avg_sentiment
FROM ranked_days
WHERE rn <= 2
ORDER BY symbol, rn;

-- ============================================================
-- Q10_central_quintiles: Central Query 1 (CTE + day_no + 1 join + NTILE(5)): Trusted sentiment quintiles vs next-day log return in bps and up-day share
-- ============================================================
WITH sent_next_ret AS (
    SELECT
        ds.symbol,
        ds.trade_date,
        ds.day_no,
        ds.avg_score AS sent_today,
        LN(p_next.close_price / p_curr.close_price) AS ret_next
    FROM daily_sentiment AS ds
    INNER JOIN prices_daily AS p_curr
        ON ds.symbol = p_curr.symbol AND ds.day_no = p_curr.day_no
    INNER JOIN prices_daily AS p_next
        ON ds.symbol = p_next.symbol AND p_next.day_no = ds.day_no + 1
    WHERE ds.n_posts >= 3
),
quintiled AS (
    SELECT
        sent_today,
        ret_next,
        NTILE(5) OVER (ORDER BY sent_today ASC) AS sent_quintile
    FROM sent_next_ret
)
SELECT
    sent_quintile,
    COUNT(*) AS n_days,
    ROUND(AVG(sent_today), 4) AS mean_sentiment,
    ROUND(AVG(ret_next) * 10000.0, 2) AS avg_next_ret_bps,
    ROUND(100.0 * AVG(CASE WHEN ret_next > 0 THEN 1.0 ELSE 0.0 END), 2) AS up_day_share_pct
FROM quintiled
GROUP BY sent_quintile
ORDER BY sent_quintile;

-- ============================================================
-- Q11_central_corr_ingredients: Central Query 2: Correlation ingredients (averages of x, y, xy, x^2, y^2) for lead (k=+1) and same-day (k=0) links
-- ============================================================
WITH lead_pairs AS (
    SELECT
        ds.avg_score AS x,
        LN(p_next.close_price / p_curr.close_price) AS y
    FROM daily_sentiment AS ds
    INNER JOIN prices_daily AS p_curr
        ON ds.symbol = p_curr.symbol AND ds.day_no = p_curr.day_no
    INNER JOIN prices_daily AS p_next
        ON ds.symbol = p_next.symbol AND p_next.day_no = ds.day_no + 1
    WHERE ds.n_posts >= 3
),
same_pairs AS (
    SELECT
        ds.avg_score AS x,
        LN(p_curr.close_price / p_prev.close_price) AS y
    FROM daily_sentiment AS ds
    INNER JOIN prices_daily AS p_curr
        ON ds.symbol = p_curr.symbol AND ds.day_no = p_curr.day_no
    INNER JOIN prices_daily AS p_prev
        ON ds.symbol = p_prev.symbol AND p_prev.day_no = ds.day_no - 1
    WHERE ds.n_posts >= 3
)
SELECT
    'lead_k+1' AS relation,
    COUNT(*) AS n,
    AVG(x) AS mean_x,
    AVG(y) AS mean_y,
    AVG(x * y) AS mean_xy,
    AVG(x * x) AS mean_x2,
    AVG(y * y) AS mean_y2
FROM lead_pairs
UNION ALL
SELECT
    'same_k0' AS relation,
    COUNT(*) AS n,
    AVG(x) AS mean_x,
    AVG(y) AS mean_y,
    AVG(x * y) AS mean_xy,
    AVG(x * x) AS mean_x2,
    AVG(y * y) AS mean_y2
FROM same_pairs;

-- ============================================================
-- Q12_extra_bot_impact: Extra Question 1: Bot impact per coin (human-only vs all-posts mean daily sentiment)
-- ============================================================
SELECT
    symbol,
    COUNT(*) AS coin_days,
    ROUND(AVG(avg_score), 4) AS human_only_mean,
    ROUND(AVG(avg_score_all), 4) AS all_posts_mean,
    ROUND(AVG(avg_score_all) - AVG(avg_score), 4) AS bot_inflation_delta
FROM daily_sentiment
GROUP BY symbol
ORDER BY bot_inflation_delta DESC;

-- ============================================================
-- Q13_extra_early_vs_late_updown: Extra Question 2: Early (UTC 00-11) vs Late (UTC 12-23) human sentiment on same-day Up vs Down days
-- ============================================================
WITH price_ret AS (
    SELECT
        p_curr.symbol,
        p_curr.trade_date,
        CASE WHEN LN(p_curr.close_price / p_prev.close_price) > 0 THEN 'Up Day' ELSE 'Down/Flat Day' END AS day_dir
    FROM prices_daily AS p_curr
    INNER JOIN prices_daily AS p_prev
        ON p_curr.symbol = p_prev.symbol AND p_prev.day_no = p_curr.day_no - 1
),
half_day_sent AS (
    SELECT
        symbol,
        post_date AS trade_date,
        CASE WHEN post_hour < 12 THEN 'Early (UTC 00-11)' ELSE 'Late (UTC 12-23)' END AS day_half,
        AVG(compound) AS half_avg_sent
    FROM posts_scored
    WHERE is_bot = 0
    GROUP BY symbol, post_date, CASE WHEN post_hour < 12 THEN 'Early (UTC 00-11)' ELSE 'Late (UTC 12-23)' END
)
SELECT
    h.day_half,
    r.day_dir,
    COUNT(*) AS coin_half_days,
    ROUND(AVG(h.half_avg_sent), 4) AS mean_sentiment
FROM half_day_sent AS h
INNER JOIN price_ret AS r
    ON h.symbol = r.symbol AND h.trade_date = r.trade_date
GROUP BY h.day_half, r.day_dir
ORDER BY h.day_half, r.day_dir;

