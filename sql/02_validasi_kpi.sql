-- =====================================================================
--  02_validasi_kpi.sql : query validasi baris & KPI baseline
--  Jalankan di pgAdmin / psql pada basis data "dw_supply_chain-final".
--  Angka yang diharapkan (baseline laporan) dicantumkan sebagai komentar.
-- =====================================================================

-- 1) Jumlah baris tiap tabel -----------------------------------------
SELECT 'stg_dataco_raw'                    AS tabel, COUNT(*) AS baris FROM public.stg_dataco_raw          -- 180.519
UNION ALL SELECT 'stg_dataco_supply_chain',          COUNT(*) FROM public.stg_dataco_supply_chain          -- 180.519
UNION ALL SELECT 'dim_customer',                     COUNT(*) FROM public.dim_customer                     -- 20.652
UNION ALL SELECT 'dim_product',                      COUNT(*) FROM public.dim_product                      -- 118
UNION ALL SELECT 'dim_date',                         COUNT(*) FROM public.dim_date                         -- 1.133
UNION ALL SELECT 'fact_sales_transactions',          COUNT(*) FROM public.fact_sales_transactions          -- 180.519
UNION ALL SELECT 'fact_shipping_lifecycle',          COUNT(*) FROM public.fact_shipping_lifecycle          -- 65.752 (di DB saat ini 0)
UNION ALL SELECT 'fact_monthly_regional_logistics',  COUNT(*) FROM public.fact_monthly_regional_logistics  -- 1.048
ORDER BY tabel;

-- 2) KPI 1 — Overall On-Time Delivery Rate ---------------------------
-- Ekspektasi: 45,18% (29.704 dari 65.752 pesanan tepat waktu)
SELECT SUM(total_order)      AS total_order,        -- 65.752
       SUM(total_late_order) AS total_late_order,   -- 36.038/36.048 tergantung grain; lihat catatan README
       ROUND(100.0 * (SUM(total_order) - SUM(total_late_order)) / SUM(total_order), 2) AS otd_pct
FROM public.fact_monthly_regional_logistics;

-- OTD per market (dari fact bulanan)
SELECT market,
       SUM(total_order) AS total_order,
       ROUND(100.0 * (SUM(total_order) - SUM(total_late_order)) / SUM(total_order), 2) AS otd_pct
FROM public.fact_monthly_regional_logistics
GROUP BY market
ORDER BY otd_pct DESC;

-- 3) KPI 2 — Average Shipping Delay (Days) by mode --------------------
-- Ekspektasi: total 0,57 hari; Second Class 2,00; First Class 1,00; Same Day 0,48; Standard Class -0,003
SELECT shipping_mode,
       COUNT(*) AS jumlah_pesanan,
       SUM(delay_days) AS total_delay_hari,
       ROUND(AVG(delay_days), 3) AS avg_delay_hari
FROM public.fact_shipping_lifecycle
GROUP BY shipping_mode
ORDER BY avg_delay_hari DESC;

-- 4) KPI 4 — Order Status Composition (butuh kolom order_status) ------
-- Ekspektasi: COMPLETE 33,03% dari 65.752 pesanan
SELECT order_status,
       COUNT(DISTINCT order_id) AS jumlah_pesanan,
       ROUND(100.0 * COUNT(DISTINCT order_id) / (SELECT COUNT(DISTINCT order_id) FROM public.fact_sales_transactions), 2) AS share_pct
FROM public.fact_sales_transactions
GROUP BY order_status
ORDER BY jumlah_pesanan DESC;

-- 5) KPI 5 — Unique Customer Share by Segment -------------------------
-- Ekspektasi: Consumer 51,79% (10.695), Corporate 30,21% (6.239), Home Office 18,00% (3.718)
SELECT customer_segment,
       COUNT(DISTINCT customer_id) AS pelanggan_unik,
       ROUND(100.0 * COUNT(DISTINCT customer_id) / (SELECT COUNT(DISTINCT customer_id) FROM public.dim_customer WHERE is_current), 2) AS share_pct
FROM public.dim_customer
WHERE is_current = TRUE
GROUP BY customer_segment
ORDER BY pelanggan_unik DESC;

-- 6) Konsistensi SCD: harus 0 baris (tidak boleh ada >1 versi aktif)
SELECT customer_id, COUNT(*) FROM public.dim_customer WHERE is_current GROUP BY customer_id HAVING COUNT(*) > 1;
SELECT product_card_id, COUNT(*) FROM public.dim_product WHERE is_current GROUP BY product_card_id HAVING COUNT(*) > 1;

-- 7) Total sales item (fact) vs agregat bulanan (harus sama; selisih pembulatan wajar < 1)
SELECT ROUND(SUM(sales), 2) AS total_sales_item FROM public.fact_sales_transactions;             -- 15.983.922,90
SELECT ROUND(SUM(total_sales), 2) AS total_sales_bulanan FROM public.fact_monthly_regional_logistics;

-- 8) Total order & late pada fakta bulanan vs fakta pengiriman (harus sama)
SELECT (SELECT COUNT(DISTINCT order_id) FROM public.fact_shipping_lifecycle)          AS order_pengiriman,
       (SELECT COUNT(DISTINCT order_id) FROM public.fact_monthly_regional_logistics)  AS order_bulanan;
