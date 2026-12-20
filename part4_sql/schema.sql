-- CryptoWatch Part 4: Portable ANSI SQL Schema
-- Compatible with MySQL 8+ and SQLite 3.25+
-- Recreates all four related tables from scratch with primary and foreign keys.

DROP TABLE IF EXISTS posts_scored;
DROP TABLE IF EXISTS daily_sentiment;
DROP TABLE IF EXISTS prices_daily;
DROP TABLE IF EXISTS coins;

CREATE TABLE coins (
    symbol      VARCHAR(10)  NOT NULL,
    name        VARCHAR(50)  NOT NULL,
    category    VARCHAR(30)  NOT NULL,
    PRIMARY KEY (symbol)
);

CREATE TABLE prices_daily (
    symbol      VARCHAR(10)  NOT NULL,
    trade_date  CHAR(10)     NOT NULL,
    day_no      INTEGER      NOT NULL,
    open_price  DOUBLE PRECISION NOT NULL,
    high_price  DOUBLE PRECISION NOT NULL,
    low_price   DOUBLE PRECISION NOT NULL,
    close_price DOUBLE PRECISION NOT NULL,
    volume_usd  DOUBLE PRECISION,
    PRIMARY KEY (symbol, trade_date),
    FOREIGN KEY (symbol) REFERENCES coins(symbol)
);

CREATE TABLE daily_sentiment (
    symbol        VARCHAR(10) NOT NULL,
    trade_date    CHAR(10)    NOT NULL,
    day_no        INTEGER     NOT NULL,
    n_posts       INTEGER     NOT NULL,
    avg_score     DOUBLE PRECISION NOT NULL,
    pos_share     DOUBLE PRECISION NOT NULL,
    neg_share     DOUBLE PRECISION NOT NULL,
    n_posts_all   INTEGER     NOT NULL,
    avg_score_all DOUBLE PRECISION NOT NULL,
    PRIMARY KEY (symbol, trade_date),
    FOREIGN KEY (symbol) REFERENCES coins(symbol)
);

CREATE TABLE posts_scored (
    post_id     VARCHAR(20)  NOT NULL,
    symbol      VARCHAR(10)  NOT NULL,
    post_date   CHAR(10)     NOT NULL,
    post_hour   INTEGER      NOT NULL,
    source      VARCHAR(20)  NOT NULL,
    is_bot      INTEGER      NOT NULL,
    raw_score   DOUBLE PRECISION NOT NULL,
    compound    DOUBLE PRECISION NOT NULL,
    label       VARCHAR(10)  NOT NULL,
    PRIMARY KEY (post_id, symbol),
    FOREIGN KEY (symbol) REFERENCES coins(symbol)
);
