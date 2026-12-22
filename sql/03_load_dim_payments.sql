-- =============================================================================
-- dim_payments
--
-- The warehouse has five dimensions but only four Talend dimension jobs:
-- products, customers, calendar and shipping. There is no fifth job for
-- payments, so this script loads dim_payments instead, into the same shape
-- tDBSCD would have produced.
--
-- Run it after 02_dwh_schema.sql and before the fact jobs: fact_order_lines
-- looks up payment_sk, so the dimension has to be populated first.
--
-- Two things about this table, straight from its DDL in 02_dwh_schema.sql:
--   * It has no SCD Type 2 columns. There is no is_active and no end date, so a
--     payment whose status changes in the source is not versioned here. Only
--     new payment_id values are inserted.
--   * That insert-only rule is also what makes a re-run safe. Running this
--     twice inserts nothing the second time.
--
-- Both database names are written out in full, so the script runs from either
-- one. If your source database is not called final_project_DEPI, change that
-- name in the FROM clause below (the loader in python/02 writes to
-- Final_Project_DEPI2 by default).
-- =============================================================================

-- Load date, in the same yyyyMMdd form as every DateKey in this warehouse.
DECLARE @EntryDateKey INT =
    CONVERT(INT, CONVERT(CHAR(8), CAST(GETDATE() AS DATE), 112));

-- The surrogate key continues from the highest one already in the dimension,
-- the way tDBSCD keeps its own sequence. On an empty table it starts at 1.
DECLARE @NextPaymentSk INT =
    ISNULL((SELECT MAX(payment_sk) FROM [final_project_DEPI_dwh].[dbo].[dim_payments]), 0);

-- 1. Payments that are not in the dimension yet.
--    A temp table first, so the source read and the insert cannot see each
--    other half way through.
IF OBJECT_ID('tempdb..#new_payments') IS NOT NULL
    DROP TABLE #new_payments;

SELECT
    p.payment_id,
    p.payment_method,
    p.status
INTO #new_payments
FROM [final_project_DEPI].[dbo].[payments] AS p
WHERE p.payment_id IS NOT NULL
  AND NOT EXISTS (
        SELECT 1
        FROM [final_project_DEPI_dwh].[dbo].[dim_payments] AS d
        WHERE d.payment_id = p.payment_id
  );

-- 2. Insert them, numbering the new rows on from the last surrogate key.
BEGIN TRANSACTION;

INSERT INTO [final_project_DEPI_dwh].[dbo].[dim_payments]
    (payment_sk, payment_id, payment_method, payment_status, entry_date_key)
SELECT
    @NextPaymentSk + ROW_NUMBER() OVER (ORDER BY payment_id) AS payment_sk,
    payment_id,
    payment_method,
    status AS payment_status,
    @EntryDateKey AS entry_date_key
FROM #new_payments;

COMMIT TRANSACTION;

-- 3. What the load did.
SELECT
    (SELECT COUNT(*) FROM #new_payments) AS rows_inserted,
    (SELECT COUNT(*) FROM [final_project_DEPI_dwh].[dbo].[dim_payments]) AS rows_in_dimension;

DROP TABLE #new_payments;

-- 4. Sanity check: one row per payment, no duplicate keys, nothing unmatched.
SELECT
    COUNT(*) AS dim_rows,
    COUNT(DISTINCT payment_id) AS distinct_payments,
    COUNT(DISTINCT payment_sk) AS distinct_keys,
    SUM(CASE WHEN payment_sk IS NULL THEN 1 ELSE 0 END) AS missing_keys
FROM [final_project_DEPI_dwh].[dbo].[dim_payments];

SELECT TOP 10
    payment_sk,
    payment_id,
    payment_method,
    payment_status,
    entry_date_key
FROM [final_project_DEPI_dwh].[dbo].[dim_payments]
ORDER BY payment_sk DESC;
