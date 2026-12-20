"""CryptoWatch Part 4 — SQLite Loader, Portable SQL Runner & Pandas Cross-Check."""
import os
import math
import sqlite3
import pandas as pd
import numpy as np

DATA_DIR = "data"
DB_PATH = "cryptowatch.db"
SCHEMA_FILE = "schema.sql"
QUERIES_FILE = "queries.sql"

def load_database():
    if os.path.exists(DB_PATH):
        os.remove(DB_PATH)
    conn = sqlite3.connect(DB_PATH)
    conn.execute("PRAGMA foreign_keys = ON;")
    # Register LN in case a platform's SQLite lacks ENABLE_MATH_FUNCTIONS
    conn.create_function("LN", 1, lambda x: math.log(x) if (x is not None and x > 0) else None)

    with open(SCHEMA_FILE, "r", encoding="utf-8") as f:
        conn.executescript(f.read())

    # Load all four CSVs using executemany
    coins = pd.read_csv(os.path.join(DATA_DIR, "coins.csv"))
    conn.executemany(
        "INSERT INTO coins (symbol, name, category) VALUES (?, ?, ?)",
        coins[["symbol", "name", "category"]].itertuples(index=False, name=None),
    )

    prices = pd.read_csv(os.path.join(DATA_DIR, "prices_daily.csv"))
    prices_rows = [
        (r.symbol, r.trade_date, int(r.day_no), float(r.open), float(r.high), float(r.low), float(r.close),
         None if pd.isna(r.volume_usd) else float(r.volume_usd))
        for r in prices.itertuples(index=False)
    ]
    conn.executemany(
        "INSERT INTO prices_daily (symbol, trade_date, day_no, open_price, high_price, low_price, close_price, volume_usd) "
        "VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
        prices_rows,
    )

    ds = pd.read_csv(os.path.join(DATA_DIR, "daily_sentiment.csv"))
    conn.executemany(
        "INSERT INTO daily_sentiment (symbol, trade_date, day_no, n_posts, avg_score, pos_share, neg_share, n_posts_all, avg_score_all) "
        "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
        ds[["symbol", "trade_date", "day_no", "n_posts", "avg_score", "pos_share", "neg_share", "n_posts_all", "avg_score_all"]]
        .itertuples(index=False, name=None),
    )

    ps = pd.read_csv(os.path.join(DATA_DIR, "posts_scored.csv"))
    conn.executemany(
        "INSERT INTO posts_scored (post_id, symbol, post_date, post_hour, source, is_bot, raw_score, compound, label) "
        "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
        ps[["post_id", "symbol", "post_date", "post_hour", "source", "is_bot", "raw_score", "compound", "label"]]
        .itertuples(index=False, name=None),
    )
    conn.commit()

    # Verify row counts & foreign key integrity
    print("=== TABLE ROW COUNTS & FOREIGN KEY CHECK ===")
    for tbl, expected in [("coins", len(coins)), ("prices_daily", len(prices)), ("daily_sentiment", len(ds)), ("posts_scored", len(ps))]:
        cnt = conn.execute(f"SELECT COUNT(*) FROM {tbl}").fetchone()[0]
        assert cnt == expected, f"Row count mismatch for {tbl}: {cnt} != {expected}"
        print(f"  {tbl:18s}: {cnt:6,d} rows (matches CSV)")
    fk_errors = conn.execute("PRAGMA foreign_key_check;").fetchall()
    assert len(fk_errors) == 0, f"Foreign key violations found: {fk_errors}"
    print("  Foreign key check : PASS (0 violations)\n")
    return conn, prices, ds

def parse_queries(path):
    with open(path, "r", encoding="utf-8") as f:
        text = f.read()
    blocks = []
    current_title = None
    buf = []
    for line in text.splitlines():
        if line.startswith("-- Q"):
            if current_title and buf:
                blocks.append((current_title, "\n".join(buf).strip()))
            current_title = line.lstrip("- ").strip()
            buf = []
        elif not line.startswith("-- ==="):
            if current_title is not None:
                buf.append(line)
    if current_title and buf:
        blocks.append((current_title, "\n".join(buf).strip()))
    return blocks

def run_all():
    conn, prices_df, ds_df = load_database()
    q_blocks = parse_queries(QUERIES_FILE)
    sql_corr_results = {}
    for title, sql in q_blocks:
        print(f"--- {title} ---")
        df_res = pd.read_sql_query(sql, conn)
        print(df_res.to_string(index=False))
        print()
        if title.startswith("Q11_"):
            for _, row in df_res.iterrows():
                cov = row["mean_xy"] - row["mean_x"] * row["mean_y"]
                vx = row["mean_x2"] - row["mean_x"] ** 2
                vy = row["mean_y2"] - row["mean_y"] ** 2
                r = cov / math.sqrt(vx * vy)
                sql_corr_results[row["relation"]] = (int(row["n"]), float(r))

    # Cross-check SQL correlations against Pandas computed from the exact same tidy CSVs
    p_curr = prices_df[["symbol", "day_no", "close"]].copy()
    p_next = prices_df[["symbol", "day_no", "close"]].copy()
    p_next["day_no"] = p_next["day_no"] - 1
    p_prev = prices_df[["symbol", "day_no", "close"]].copy()
    p_prev["day_no"] = p_prev["day_no"] + 1

    trusted = ds_df[ds_df["n_posts"] >= 3][["symbol", "day_no", "avg_score"]]
    pd_lead = trusted.merge(p_curr, on=["symbol", "day_no"]).merge(p_next, on=["symbol", "day_no"], suffixes=("_curr", "_next"))
    pd_lead["ret_next"] = np.log(pd_lead["close_next"] / pd_lead["close_curr"])
    pd_lead_r = float(pd_lead["avg_score"].corr(pd_lead["ret_next"]))

    pd_same = trusted.merge(p_curr, on=["symbol", "day_no"]).merge(p_prev, on=["symbol", "day_no"], suffixes=("_curr", "_prev"))
    pd_same["ret_same"] = np.log(pd_same["close_curr"] / pd_same["close_prev"])
    pd_same_r = float(pd_same["avg_score"].corr(pd_same["ret_same"]))

    print("=== SQL vs PANDAS CROSS-CHECK ===")
    print(f"Lead (k=+1)     -> SQL: n={sql_corr_results['lead_k+1'][0]}, r={sql_corr_results['lead_k+1'][1]:+.6f} | "
          f"Pandas: n={len(pd_lead)}, r={pd_lead_r:+.6f}")
    print(f"Same-Day (k=0)  -> SQL: n={sql_corr_results['same_k0'][0]}, r={sql_corr_results['same_k0'][1]:+.6f} | "
          f"Pandas: n={len(pd_same)}, r={pd_same_r:+.6f}")

    assert sql_corr_results["lead_k+1"][0] == len(pd_lead)
    assert sql_corr_results["same_k0"][0] == len(pd_same)
    assert math.isclose(sql_corr_results["lead_k+1"][1], pd_lead_r, rel_tol=1e-9, abs_tol=1e-9)
    assert math.isclose(sql_corr_results["same_k0"][1], pd_same_r, rel_tol=1e-9, abs_tol=1e-9)
    print("PASS: SQL and Pandas row counts and correlations match to 9+ decimal places!")
    conn.close()

if __name__ == "__main__":
    run_all()
