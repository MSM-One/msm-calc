-- ============================================================================
-- MIGRATION: 012_canonical_report_date_ist.sql
-- DESCRIPTION: Unify all reporting views & RPCs to use the single canonical
--              IST report date: (COALESCE(t.date, t.created_at) AT TIME ZONE 'Asia/Kolkata')::date
--              while preserving created_at for audit/display timestamps.
-- APP: MSM One (Metaroll Steel Mart Operating System)
-- ============================================================================

-- Ensure transactions.date exists cleanly if an older snapshot omitted it
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS date timestamptz;

CREATE INDEX IF NOT EXISTS idx_transactions_report_date_ist
  ON public.transactions (((COALESCE(date, created_at) AT TIME ZONE 'Asia/Kolkata')::date));

-- 1. Stock Movement Report RPC (Today's Summary / Stock Movement / Ledger Opening)
CREATE OR REPLACE FUNCTION public.get_stock_movement_report(
  start_date timestamp with time zone,
  end_date timestamp with time zone,
  loc_filter text DEFAULT 'ALL'::text
)
RETURNS TABLE(
  material_id bigint,
  item_name text,
  size_id bigint,
  size_label text,
  location text,
  opening_stock_mt numeric,
  period_in_mt numeric,
  period_out_mt numeric,
  closing_stock_mt numeric
)
LANGUAGE plpgsql
SECURITY INVOKER
AS $function$
DECLARE
  v_start_ist_date date := (start_date AT TIME ZONE 'Asia/Kolkata')::date;
  v_end_ist_date   date := (end_date AT TIME ZONE 'Asia/Kolkata')::date;
BEGIN
  RETURN QUERY
  WITH base_sizes AS (
    SELECT
      s.id AS size_id,
      s.material_id,
      COALESCE(m.item_name, 'General Material') AS item_name,
      s.size_label
    FROM public.item_sizes s
    JOIN public.materials m ON m.id = s.material_id
  ),
  raw_movements AS (
    -- Source / Primary movements
    SELECT
      t.size_id,
      (COALESCE(t.date, t.created_at) AT TIME ZONE 'Asia/Kolkata')::date AS report_ist_date,
      t.type,
      t.txn_id,
      UPPER(COALESCE(t.txn_type, t.type, '')) AS txn_type,
      CASE
        WHEN UPPER(TRIM(COALESCE(t.location, ''))) LIKE '%FACTORY%'
          OR UPPER(TRIM(COALESCE(t.location, ''))) LIKE '%PLANT%' THEN 'FACTORY'
        ELSE 'YARD'
      END AS location,
      COALESCE(t.qty_mt, 0) AS qty_mt,
      false AS is_transfer_dest
    FROM public.transactions t
    WHERE COALESCE(t.is_reversed, false) = false
      AND UPPER(COALESCE(t.txn_type, '')) <> 'PURCHASE'
      AND UPPER(COALESCE(t.type, ''))     <> 'PURCHASE'
      AND COALESCE(t.txn_id, '') NOT LIKE 'S-17%'
      AND COALESCE(t.txn_id, '') NOT LIKE 'IN_V_%'

    UNION ALL

    -- Transfer destination movements (inward to to_location)
    SELECT
      t.size_id,
      (COALESCE(t.date, t.created_at) AT TIME ZONE 'Asia/Kolkata')::date AS report_ist_date,
      t.type,
      t.txn_id,
      'TRANSFER_IN' AS txn_type,
      CASE
        WHEN UPPER(TRIM(COALESCE(t.to_location, ''))) LIKE '%FACTORY%'
          OR UPPER(TRIM(COALESCE(t.to_location, ''))) LIKE '%PLANT%' THEN 'FACTORY'
        ELSE 'YARD'
      END AS location,
      COALESCE(t.qty_mt, 0) AS qty_mt,
      true AS is_transfer_dest
    FROM public.transactions t
    WHERE COALESCE(t.is_reversed, false) = false
      AND UPPER(COALESCE(t.txn_type, t.type, '')) = 'TRANSFER'
      AND COALESCE(t.to_location, '') <> ''
      AND UPPER(COALESCE(t.txn_type, '')) <> 'PURCHASE'
      AND UPPER(COALESCE(t.type, ''))     <> 'PURCHASE'
      AND COALESCE(t.txn_id, '') NOT LIKE 'S-17%'
      AND COALESCE(t.txn_id, '') NOT LIKE 'IN_V_%'
  ),
  size_txns AS (
    SELECT
      t.size_id,
      t.location,

      -- Opening Stock: baseline opening OR movements strictly before start IST date
      ROUND(SUM(
        CASE
          WHEN (t.report_ist_date < v_start_ist_date OR t.type = 'OPENING' OR t.txn_id LIKE 'OPENING-%')
               AND t.txn_type IN ('IN','INWARD','OPENING_STOCK','OPENING','RETURN','ADJUSTMENT','TRANSFER_IN')
            THEN t.qty_mt
          WHEN t.report_ist_date < v_start_ist_date
               AND t.txn_type IN ('OUT','OUTWARD','SALE','TRANSFER','RESERVE')
            THEN -t.qty_mt
          ELSE 0
        END
      )::numeric, 3) AS opening_stock_mt,

      -- Period Inward: movements within [v_start_ist_date, v_end_ist_date]
      ROUND(SUM(
        CASE
          WHEN t.report_ist_date BETWEEN v_start_ist_date AND v_end_ist_date
               AND t.type <> 'OPENING' AND t.txn_id NOT LIKE 'OPENING-%'
               AND t.txn_type IN ('IN','INWARD','RETURN','ADJUSTMENT','TRANSFER_IN')
            THEN t.qty_mt
          ELSE 0
        END
      )::numeric, 3) AS period_in_mt,

      -- Period Outward: physical outward within [v_start_ist_date, v_end_ist_date]
      ROUND(SUM(
        CASE
          WHEN t.report_ist_date BETWEEN v_start_ist_date AND v_end_ist_date
               AND t.txn_type IN ('OUT','OUTWARD','SALE','TRANSFER','RESERVE')
            THEN t.qty_mt
          ELSE 0
        END
      )::numeric, 3) AS period_out_mt,

      -- Closing Stock: net physical stock up to v_end_ist_date
      ROUND(SUM(
        CASE
          WHEN (t.report_ist_date <= v_end_ist_date OR t.type = 'OPENING' OR t.txn_id LIKE 'OPENING-%')
               AND t.txn_type IN ('IN','INWARD','OPENING_STOCK','OPENING','RETURN','ADJUSTMENT','TRANSFER_IN')
            THEN t.qty_mt
          WHEN t.report_ist_date <= v_end_ist_date
               AND t.txn_type IN ('OUT','OUTWARD','SALE','TRANSFER','RESERVE')
            THEN -t.qty_mt
          ELSE 0
        END
      )::numeric, 3) AS closing_stock_mt

    FROM raw_movements t
    WHERE (loc_filter = 'ALL'
           OR t.location = CASE
                             WHEN UPPER(TRIM(loc_filter)) LIKE '%FACTORY%' OR UPPER(TRIM(loc_filter)) LIKE '%PLANT%' THEN 'FACTORY'
                             ELSE 'YARD'
                           END)
    GROUP BY t.size_id, t.location
  )
  SELECT
    b.material_id,
    b.item_name,
    b.size_id,
    b.size_label,
    COALESCE(st.location, CASE WHEN loc_filter = 'ALL' THEN 'YARD' ELSE (CASE WHEN UPPER(TRIM(loc_filter)) LIKE '%FACTORY%' OR UPPER(TRIM(loc_filter)) LIKE '%PLANT%' THEN 'FACTORY' ELSE 'YARD' END) END) AS location,
    COALESCE(st.opening_stock_mt, 0.000) AS opening_stock_mt,
    COALESCE(st.period_in_mt, 0.000) AS period_in_mt,
    COALESCE(st.period_out_mt, 0.000) AS period_out_mt,
    COALESCE(st.closing_stock_mt, 0.000) AS closing_stock_mt
  FROM base_sizes b
  LEFT JOIN size_txns st ON st.size_id = b.size_id
  WHERE (COALESCE(st.opening_stock_mt, 0) <> 0
      OR COALESCE(st.period_in_mt, 0) <> 0
      OR COALESCE(st.period_out_mt, 0) <> 0
      OR COALESCE(st.closing_stock_mt, 0) <> 0);
END;
$function$;

-- 2. Stock Ledger RPC (ordered & balanced using COALESCE(date, created_at))
CREATE OR REPLACE FUNCTION public.get_stock_ledger(
  p_material_id bigint,
  p_size_id bigint DEFAULT NULL::bigint
)
RETURNS TABLE(
  txn_id bigint,
  created_at timestamp with time zone,
  txn_type text,
  qty_mt numeric,
  location text,
  remark text,
  running_balance_mt numeric
)
LANGUAGE plpgsql
SECURITY INVOKER
AS $function$
BEGIN
  RETURN QUERY
  SELECT
    t.id AS txn_id,
    COALESCE(t.date, t.created_at) AS created_at,
    t.txn_type,
    t.qty_mt,
    COALESCE(UPPER(TRIM(t.location)), 'YARD') AS location,
    t.remark,
    SUM(
      CASE
        WHEN UPPER(t.txn_type) IN ('IN','INWARD','OPENING_STOCK','OPENING','RETURN','ADJUSTMENT')
          THEN t.qty_mt
        WHEN UPPER(t.txn_type) IN ('OUT','OUTWARD','SALE','TRANSFER','RESERVE')
          THEN -t.qty_mt
        ELSE 0
      END
    ) OVER (ORDER BY COALESCE(t.date, t.created_at) ASC, t.created_at ASC ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running_balance_mt
  FROM public.transactions t
  WHERE t.material_id = p_material_id
    AND (p_size_id IS NULL OR t.size_id = p_size_id)
    AND COALESCE(t.is_reversed, false) = false
    AND UPPER(COALESCE(t.txn_type, '')) <> 'PURCHASE'
    AND UPPER(COALESCE(t.type, ''))     <> 'PURCHASE'
    AND COALESCE(t.txn_id, '') !~~ 'IN_V_%'
  ORDER BY COALESCE(t.date, t.created_at) ASC, t.created_at ASC;
END;
$function$;

-- 3. Today's Summary View (IST canonical date)
DROP VIEW IF EXISTS public.v_todays_summary CASCADE;
CREATE OR REPLACE VIEW public.v_todays_summary
WITH (security_invoker = true) AS
SELECT
  COALESCE(UPPER(t.location), 'YARD') AS location,
  COALESCE(UPPER(t.txn_type), UPPER(t.type), 'IN') AS txn_type,
  COALESCE(m.item_name, 'General Material') AS item_name,
  COALESCE(s.size_label, 'General') AS size_label,
  SUM(COALESCE(t.qty_mt, 0))::numeric(12, 4) AS total_qty_mt,
  COUNT(t.id) AS tx_count
FROM public.transactions t
LEFT JOIN public.materials m ON m.id = t.material_id
LEFT JOIN public.item_sizes s ON s.id = t.size_id
WHERE COALESCE(t.is_reversed, false) = false
  AND UPPER(COALESCE(t.txn_type, '')) <> 'PURCHASE'
  AND UPPER(COALESCE(t.type, ''))     <> 'PURCHASE'
  AND COALESCE(t.txn_id, '') NOT LIKE 'S-17%'
  AND COALESCE(t.txn_id, '') NOT LIKE 'IN_V_%'
  AND (COALESCE(t.date, t.created_at) AT TIME ZONE 'Asia/Kolkata')::date = (NOW() AT TIME ZONE 'Asia/Kolkata')::date
GROUP BY COALESCE(UPPER(t.location), 'YARD'), COALESCE(UPPER(t.txn_type), UPPER(t.type), 'IN'), m.item_name, s.size_label;

GRANT EXECUTE ON FUNCTION public.get_stock_movement_report(timestamp with time zone, timestamp with time zone, text) TO anon, authenticated, postgres;
GRANT EXECUTE ON FUNCTION public.get_stock_ledger(bigint, bigint) TO anon, authenticated, postgres;
GRANT SELECT ON public.v_todays_summary TO anon, authenticated, postgres;

NOTIFY pgrst, 'reload schema';
