# DataCo Supply Chain — Data Warehouse & Business Intelligence

Repositori ini berisi hasil pengerjaan **Data Warehouse `dw_supply_chain-final`** untuk proyek Final Project Business Intelligence (DataCo Global Supply Chain): rancangan skema bintang, paket ETL Pentaho, data hasil olahan, dashboard Power BI, dan laporan.

- **Sumber data:** `DataCoSupplyChainDataset.csv` — 180.519 baris item pesanan, 53 kolom, pemisah `;`, encoding Latin-1, periode 1 Januari 2015 – 31 Januari 2018.
- **Grain fakta:** item pesanan (transaksi), siklus pengiriman per pesanan, dan snapshot bulanan per negara.
- **Alat:** PostgreSQL 17, Pentaho Data Integration (Spoon/PDI) 10.2, Power BI Desktop, Microsoft Word.

## Struktur Repositori

```text
dw_supply_chain-final/
├── README.md
├── sql/
│   ├── 01_create_tables.sql        # DDL staging + 3 dimensi + 3 fakta (star schema)
│   └── 02_validasi_kpi.sql         # query cek jumlah baris & baseline 5 KPI
├── etl/
│   ├── etl_dim_customer.ktr                    # ETL 1  → dim_customer (SCD Type 2)
│   ├── etl_dim_product.ktr                     # ETL 2  → dim_product (SCD Type 2/1)
│   ├── ETL_Fact_Sales_Transactions.ktr         # ETL 3  → fact_sales_transactions
│   ├── etl_fact_shipping_lifecycle.ktr         # ETL 4  → fact_shipping_lifecycle
│   └── etl_fact_monthly_regional_logistics.ktr # ETL 5  → fact_monthly_regional_logistics
├── data/
│   ├── dim_customer.csv                   # 20.652 baris
│   ├── dim_product.csv                    # 118 baris
│   ├── dim_date.csv                       # 1.133 baris (1 Jan 2015 – 6 Feb 2018)
│   ├── fact_sales_transactions.csv        # 180.519 baris
│   ├── fact_shipping_lifecycle.csv        # 65.752 baris
│   ├── fact_monthly_regional_logistics.csv# 1.048 baris (bulan × market × region × negara)
│   ├── kpi_summary.csv                    # ringkasan angka baseline
│   ├── kpi_otd_by_market.csv
│   └── kpi_otd_by_country_region.csv
├── dashboard/
│   ├── tugas_akhir.pbix                   # dashboard Power BI (halaman utama + 5 halaman KPI)
│   ├── fig4_dashboard_utama.png
│   ├── fig5_kpi1_otd.png  … fig9_kpi5_segment.png
│   ├── otd_map_user.jpg                   # filled map "On-Time Delivery Rate by Country" (asli)
│   └── otd_map_country.png                # versi potong judul untuk laporan
└── report/
    ├── Laporan_Final_Project_BI_DataCo_Supply_Chain.docx
    └── Laporan_Final_Project_BI_DataCo_Supply_Chain.pdf
```

## Skema Data Warehouse (Star Schema)

| Tabel | Jenis | Grain / isi | Baris | KPI |
|---|---|---|---:|---|
| `dim_customer` | Dimensi (SCD Type 2) | Pelanggan: nama, segmen, kota, negara bagian, negara, kode pos; `customer_key` surrogate, `is_current` | 20.652 | KPI 5 |
| `dim_product` | Dimensi (SCD Type 2/1) | Produk: nama, kategori, departemen, status, harga; `product_key` surrogate | 118 | KPI 4 |
| `dim_date` | Dimensi statis | Kalender harian 1 Jan 2015 – 6 Feb 2018 (`date_key` = YYYYMMDD) | 1.133 | semua |
| `fact_sales_transactions` | Fact transaksional | Satu item pesanan (`order_item_id`): kuantitas, harga, diskon, sales, profit, `order_status` (degenerate dimension) | 180.519 | KPI 3, 4 |
| `fact_shipping_lifecycle` | Accumulating snapshot | Satu siklus kirim per pesanan: `order_date → shipping_date`, `days_scheduled`, `days_real`, `delay_days`, mode, flag terlambat | 65.752 | KPI 2 |
| `fact_monthly_regional_logistics` | Periodic snapshot | Satu bulan × market × region × negara: `total_order`, `total_late_order`, `total_sales` | 1.048 | KPI 1 |

Relasi: `fact_sales_transactions` → `dim_customer (customer_key)`, `dim_product (product_key)`, `dim_date (date_key)`; `fact_monthly_regional_logistics` → `dim_date (month_date_key)`; `fact_shipping_lifecycle` → `dim_date (order_date_key` aktif, `shipping_date_key` tidak aktif).

## Lima KPI & Baseline Aktual

| KPI | Rumus | Baseline | Target | Visual |
|---|---|---:|---|---|
| 1. Overall On-Time Delivery Rate | (total_order − total_late_order) ÷ total_order | **45,18%** (29.704 dari 65.752 pesanan) | ≥ 90% (asumsi) | Peta dunia OTD per negara + donut |
| 2. Average Shipping Delay (Days) | AVG(days_real − days_scheduled) per shipping mode | **0,57 hari** (Second Class 2,00; First Class 1,00; Same Day 0,48; Standard Class −0,003) | ≤ 0,5 hari (asumsi) | Bar per mode |
| 3. Monthly Net Profit (USD) | profit per pesanan dijumlahkan per bulan (37 bulan) | total **$845.770**, rata-rata **$22.859/bln**; puncak Jan 2018 $36.955 | ≥ $25.000/bln (asumsi) | Line bulanan + bar kuartalan |
| 4. Order Status Composition in Top 10 Categories | DISTINCTCOUNT(order_id) per (kategori, status) ÷ total kategori | COMPLETE **33,03%** dari 65.752 pesanan | COMPLETE ≥ 40% (asumsi) | 100% stacked bar |
| 5. Unique Customer Share by Segment | DISTINCTCOUNT(customer_id) per segmen ÷ total pelanggan unik (`is_current = true`) | Consumer **51,79%**, Corporate **30,21%**, Home Office **18,00%** | Deskriptif | Donut + bar |

Angka lain: total penjualan item **$15.983.922,90**; 65.752 pesanan; 20.652 pelanggan unik; 118 produk; 50 kategori; 11 departemen; 5 market.

## Alur ETL (Pentaho)

| Urutan | Paket | Sumber → target | KPI |
|---|---|---|---:|
| 1 | `etl_dim_customer.ktr` | `stg_dataco_supply_chain` → `dim_customer` (Dimension lookup/update, SCD 2) | 5 |
| 2 | `etl_dim_product.ktr` | CSV/`stg.sales_clean` → `dim_product` (SCD 2 untuk harga, Type 1 untuk atribut lain) | 4 |
| 3 | `ETL_Fact_Sales_Transactions.ktr` | `stg_dataco_supply_chain` ⋈ `dim_customer`, `dim_product`, `dim_date` → `fact_sales_transactions` | 3 (dan 4) |
| 4 | `etl_fact_shipping_lifecycle.ktr` | CSV (dedup per `order_id`) → `fact_shipping_lifecycle` | 2 |
| 5 | `etl_fact_monthly_regional_logistics.ktr` | `stg_dataco_supply_chain` (agregasi bulan × market × region × negara) → `fact_monthly_regional_logistics` | 1 |

Urutan eksekusi: ETL 1 & 2 → ETL 3 → ETL 4 & 5. `dim_date` (1.133 hari) diisi lebih dulu sebelum ETL 3–5.

## Cara Menjalankan Ulang

1. Buat basis data di PostgreSQL, misalnya `CREATE DATABASE "dw_supply_chain-final";`.
2. Jalankan `sql/01_create_tables.sql` pada basis data tersebut (staging, dimensi, fakta, indeks).
3. Muat `stg_dataco_raw` dari CSV (53 kolom teks, encoding Latin-1, delimiter `;`) lalu bentuk `stg_dataco_supply_chain` (33 kolom).
4. Sesuaikan koneksi database di berkas `.ktr` (nama database dan port; KTR saat ini memakai `dw_supply_chain` port 5432).
5. Jalankan paket ETL sesuai urutan di atas melalui Pentaho Spoon, lalu cek hasilnya dengan `sql/02_validasi_kpi.sql`.
6. Buka `dashboard/tugas_akhir.pbix`, arahkan sumber data ke basis data, lalu refresh.

> **Catatan tentang `data/*.csv`:** berkas CSV di repositori ini adalah ekspor tabel-tabel star schema yang diolah ulang dari dataset mentah DataCo (bukan `pg_dump`, karena kredensial PostgreSQL tidak disertakan). Jumlah baris, total sales, OTD, delay, komposisi status, dan share segmen sudah dicocokkan dengan angka baseline laporan.

## Catatan Kualitas Data & Pekerjaan Lanjutan (Minggu 16)

- **`fact_shipping_lifecycle` di basis data masih 0 baris.** Ekspor di repo (`data/fact_shipping_lifecycle.csv`) sudah berisi 65.752 baris hasil pengolahan ulang; ETL 4 perlu dijalankan dan diverifikasi.
- **ETL 3 (`ETL_Fact_Sales_Transactions.ktr`)** menulis ke tabel uji `fact_sales_transactions_pdi_test` dan belum membawa kolom `order_status` (padahal KPI 4 membutuhkannya sebagai degenerate dimension).
- **ETL 5 (`etl_fact_monthly_regional_logistics.ktr`)** memakai regex `\.(?=.*\.)` untuk membuang titik ribuan pada `total_sales`; pola ini salah sehingga total sales membengkak. Total sales item yang benar adalah **$15.983.922,90**.
- **Konsistensi penamaan:** berkas KTR memakai database `dw_supply_chain` port 5432, sedangkan pemeriksaan pgAdmin memakai `dw_supply_chain-final`. Samakan sebelum eksekusi.
- **Model Power BI:** relasi `fact_monthly_regional_logistics` dan `fact_shipping_lifecycle` ke `dim_date` masih terbaca 1:1 dua arah; ubah menjadi banyak-ke-satu satu arah dari dimensi ke fakta. Measure `Overall On-Time Delivery Rate` di `v_kpi_otd_rate_by_region` masih mengurangi `total_order` dengan `target_otd_rate_pct`; seharusnya dengan `total_late_order`.
- **Profit per pesanan:** kolom `order_profit_per_order` berulang di setiap item pesanan dan nilainya dapat berbeda antar item. KPI profit dihitung sekali per pesanan; rincian definisi ada di laporan (Bab 6).
- **Peta OTD per negara:** filled map Power BI mencocokkan nama negara dengan basis data geografis Bing. Nama negara di dataset mentah berbahasa Spanyol (`Estados Unidos`, `Canadá`, dst.) sehingga perlu dipetakan ke nama standar agar semua negara tampil.

## Laporan & Visualisasi

- Laporan lengkap: `report/Laporan_Final_Project_BI_DataCo_Supply_Chain.pdf` (24 halaman) dan versi `.docx`.
- Visualisasi dashboard: `dashboard/fig4_dashboard_utama.png` (halaman utama) dan `dashboard/fig5_kpi1_otd.png` … `fig9_kpi5_segment.png` (lima halaman KPI).
- Visual utama KPI 1 adalah peta dunia **On-Time Delivery Rate by Country** (`dashboard/otd_map_user.jpg` / `otd_map_country.png`).

## Sumber Data

Dataset publik *DataCo Global Supply Chain* (Kaggle). Dashboard, ETL, skema, dan laporan merupakan hasil kerja kelompok untuk Final Project Business Intelligence.
