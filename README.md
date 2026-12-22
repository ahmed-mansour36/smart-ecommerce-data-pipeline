![Smart E-Commerce Data Pipeline](docs/banner.png)

# Smart E-Commerce Data Pipeline

![Python](https://img.shields.io/badge/Python-3776AB?style=flat-square)
![pandas](https://img.shields.io/badge/pandas-150458?style=flat-square)
![SQL Server](https://img.shields.io/badge/SQL_Server-CC2927?style=flat-square)
![Talend](https://img.shields.io/badge/Talend-FF6D70?style=flat-square)
![Apache Airflow](https://img.shields.io/badge/Apache_Airflow-017CEE?style=flat-square)
![Docker](https://img.shields.io/badge/Docker-2496ED?style=flat-square)
![Power BI](https://img.shields.io/badge/Power_BI-B45309?style=flat-square)

Eleven e-commerce tables sat in SQL Server with no order-level history, prices in a single currency, and a share of duplicate and incomplete rows. This project turns them into a data warehouse that can answer revenue, retention and demand questions, and keeps it current with a scheduled ETL.

DEPI capstone project, delivered December 2025 by a team of seven.

## At a glance

- **Data** · 11 source tables, 50,000 orders, 200,000 order items, 30,000 reviews
- **Warehouse** · 5 dimensions and 4 fact tables in a galaxy schema, history tracked with SCD Type 2
- **ETL** · 8 Talend jobs: 4 dimension, 3 fact, 1 master
- **Automation** · Airflow every 5 minutes, Docker, Power BI dashboard

[Architecture](#architecture) · [Dashboards](#dashboards) · [Warehouse model](#warehouse-model) · [ETL with Talend](#etl-with-talend) · [Orchestration](#orchestration) · [What is in this repository](#what-is-in-this-repository) · [How to reproduce](#how-to-reproduce) · [Team](#team)

## What the pipeline does

- Collects a Kaggle e-commerce dataset, extends it with rows generated in Python, and prices it in EUR and EGP as well as USD through a currency API.
- Cleans it in Python: fills missing values, removes duplicates, handles outliers, standardises dates and data types.
- Loads the clean data into SQL Server as 11 related tables.
- Builds a galaxy-schema warehouse on top: 5 dimensions, 4 fact tables, history tracked with SCD Type 2.
- Loads the warehouse with eight Talend jobs, seven of them orchestrated by one master job.
- Feeds dashboards and two models from the warehouse: a neural network for next-month sales, and logistic regression that classifies a product as high or low demand.

## Architecture

```mermaid
flowchart LR
    subgraph SRC["Sources"]
        direction TB
        A["Kaggle e-commerce CSVs"]
        B["Python Faker<br/>generated rows"]
        C["Currency API<br/>EUR and EGP prices"]
    end
    D["Python<br/>cleaning and validation"]
    E[("SQL Server<br/>source DB<br/>11 tables")]
    F["Talend<br/>8 ETL jobs"]
    G[("SQL Server<br/>data warehouse<br/>galaxy schema")]
    H["Power BI<br/>KPI dashboards"]
    I["Python models<br/>sales forecast<br/>demand classification"]
    J["Airflow in Docker<br/>5-minute schedule"]

    SRC --> D
    D --> E
    E --> F
    F --> G
    G --> H
    G --> I
    F -. 5-minute schedule .-> J

    classDef src fill:#152A45,stroke:#3A5F8C,color:#DCE8F5
    classDef prep fill:#1D3A5C,stroke:#3A5F8C,color:#E3ECF7
    classDef db fill:#0E3A38,stroke:#2DD3BE,color:#DFF6F2
    classDef etl fill:#24344E,stroke:#5B7FA8,color:#E6EEF8
    classDef out fill:#2DD3BE,stroke:#1C9E90,color:#07222A
    classDef sched fill:#123A46,stroke:#2DD3BE,color:#CFEFEA

    class A,B,C src
    class D prep
    class E,G db
    class F etl
    class H,I out
    class J sched
```

Two more layers sit outside the core flow: the Airflow DAGs in Docker re-run the load every five minutes, and the whole pipeline was also deployed on Azure Data Factory with bronze, silver and gold layers.

## Dashboards

The warehouse feeds a Power BI dashboard built for the business questions the source could not answer: where revenue comes from, who the repeat customers are, how people pay, what sells, where orders get stuck, and what customers rate.

![Power BI dashboard](docs/04-powerbi-dashboard.jpg)

*Order value by date across the three currencies, top customers by order count, payment method split, quantity by product, order count by status, and rating by product.*

## Warehouse model

A galaxy schema: four fact tables sharing the same conformed dimensions, rather than one central fact with everything hanging off it. Dates are integers in `yyyyMMdd` form (`20251201`), so every date column on a fact is a key into `dim_calendar` rather than a loose `DATE`.

| Table | Grain | Purpose |
|---|---|---|
| `dim_calendar` | one row per day, 1900-01-01 to 2050-12-31 | every date on every fact joins here: day, week, month, quarter, year, weekend flag |
| `dim_customers` | one row per customer address version | who bought, and where they lived at the time. SCD Type 2 on address, with `address_effective_date_key`, `address_termination_date_key` and `is_active` |
| `dim_products` | one row per product price version | what was sold, at the price of that period. SCD Type 2 on price, with `price_start_date_key`, `price_end_date_key` and `price_is_active` |
| `dim_payments` | one row per payment record | payment method and payment status. Loaded by `sql/03_load_dim_payments.sql`, not by a Talend job |
| `dim_shipping` | one row per shipment | carrier, tracking number and shipping status |
| `fact_order_lines` | one row per order item | the revenue table: quantity, unit price, `line_total_price`, and keys to customer, product, shipping, payment plus four dates (order, shipping, delivery, payment) |
| `fact_cart_lines` | one row per cart item | what people put in a cart, joined back to orders to see what converted and what was abandoned |
| `fact_reviews` | one row per review | rating and comment per customer and product |
| `fact_inventory` | one row per product per date | stock on hand, calculated as source stock minus units sold |

Every dimension carries an `entry_date_key` column, the load timestamp the SCD component uses to tell a changed record from an unchanged one. `dim_calendar` is generated, not imported: a recursive CTE walks 1900 to 2050 and derives every attribute, including an ISO week number and an `IsWeekend` flag, with `MAXRECURSION 0` so the range is not cut short.

The source had no order-lines table, which is why order-level analysis was not possible before this model. `fact_order_lines` is the answer to that, built by joining `order_items` to `orders`, `shipping` and `payments`, and multiplying quantity by unit price.

## ETL with Talend

Eight jobs, in three groups.

**Four dimension jobs** (products, customers, calendar, shipping), each the same shape: `tDBConnection` to SQL Server, `tDBInput` to read the source, `tMap` for the transformations, `tDBSCD` in Type 2 mode to detect changes and retire old versions, `tDBOutput` to write the dimension. Rejected rows leave the SCD component on a separate flow into `tLogRow`, so a rejected record shows up in the run log instead of disappearing.

![Talend master job](docs/01-talend-master-job.jpg)

*Master job: `tRunJob_1` through `tRunJob_7` chained on `OnSubjobOk`, so all four dimension jobs finish before the first fact job starts.*

**Three fact jobs** (orders, reviews, inventory). Each reads the source, resolves the natural keys to surrogate keys with dimension lookups inside a `tMap`, calculates measures such as `line_total_price`, and writes the fact table. Facts always point at the current version of a dimension, never at a retired one.

![Talend dimension job](docs/02-talend-dimension-job-scd-type-2.jpg)

*A dimension job: connection, input, map, SCD Type 2, output, with the rejects flow going to `tLogRow`.*

![Talend fact job](docs/03-talend-fact-job-dimension-lookups.jpg)

*A fact job: order lines arrive from the source database, three dimension lookups resolve inside `tMap_2`, and the result lands in `fact_order_lines`.*

One dimension has no Talend job. `dim_payments` is loaded by `sql/03_load_dim_payments.sql`, which inserts one row per payment and carries the surrogate key on from the highest one already in the table. Run it before the fact jobs, because `fact_order_lines` looks up `payment_sk`.

## Orchestration

The pipeline runs every five minutes. Airflow schedules it: the four dimension jobs go out together, the three fact jobs wait for all four, because a fact row cannot resolve `customer_sk` or `product_sk` until the dimension has landed. Each task retries twice, one run at a time, and no backfill on a cold start.

The DAG here is the orchestration layer for the pipeline: it treats the eight Talend jobs as its units of work and puts a schedule, retries and a run history around them. It can also run the master job instead of the seven, which is the orchestration the project itself used; the two modes are exclusive so no fact table is loaded twice.

| File | What it is |
|---|---|
| [`airflow/dags/ecommerce_pipeline_dag.py`](airflow/dags/ecommerce_pipeline_dag.py) | The DAG: four dimension tasks, then three fact tasks, with the master job as an alternative run mode |
| [`airflow/docker-compose.yaml`](airflow/docker-compose.yaml) | Airflow 2.10 with a Postgres metadata database, the DAGs folder and the built Talend jobs mounted |
| [`airflow/README.md`](airflow/README.md) | How to start it, the environment variables it reads, what each task does, and what goes wrong first |

## What is in this repository

| Path | What it is |
|---|---|
| `sql/01_source_exploration.sql` | Profiling against the source database: row checks on all 11 tables, the distinct values behind order, payment and shipping status, the first draft of the model, and a seeded `dim_status` lookup with 12 status codes |
| `sql/02_dwh_schema.sql` | The warehouse DDL as it was created: `dim_calendar` and its recursive CTE, the five dimensions, the four fact tables, and the join queries each table was built from |
| `sql/03_load_dim_payments.sql` | Loads `dim_payments` from the source `payments` table, since no Talend job covers that dimension: one row per payment, surrogate keys continuing from the highest one already there, safe to re-run |
| `python/01_generate_synthetic_data.py` | Builds the eleven source CSVs with Faker, numpy and random: 10,000 customers, 200,000 order items, 50,000 orders and the rest, every generator seeded at 42 |
| `python/02_load_to_sql_server.py` | Batched pandas loader into SQL Server, date columns cast to `DATE`, resumable through `state.json` |
| `python/README.md` | What each script does, the order to run them, the packages they need, and the settings to change before the first run |
| `docs/banner.png` | The header image at the top of this page |
| `docs/01-talend-master-job.jpg` | Screenshot of the master job |
| `docs/02-talend-dimension-job-scd-type-2.jpg` | Screenshot of a dimension job with SCD Type 2 |
| `docs/03-talend-fact-job-dimension-lookups.jpg` | Screenshot of a fact job with dimension lookups |
| `docs/04-powerbi-dashboard.jpg` | Screenshot of the Power BI dashboard: six visuals on orders, customers, payments, products and ratings |
| `docs/smart-ecommerce-data-pipeline-deck.pdf` | The 28-slide project deck: architecture, data sources, warehouse model, all eight ETL jobs, Airflow and Docker automation, the Azure bronze, silver and gold layers, dashboards, and the two models |
| `airflow/dags/ecommerce_pipeline_dag.py` | The DAG: four dimension tasks, then three fact tasks, with the master job as an alternative run mode |
| `airflow/docker-compose.yaml` | Airflow 2.10 with a Postgres metadata database, the DAGs folder and the built Talend jobs mounted |
| `airflow/README.md` | How to start it, the environment variables it reads, and what each task does |

Not in this repository yet: the Talend job exports (`.item`), the incremental-load script, the `.pbix` dashboard file, and the source dataset. The deck shows what each of them does, and the dashboard screenshot above is the built report itself, so the dashboard work is visible even without the `.pbix`. Adding one back is a one-line edit to the table above.

## How to reproduce

What runs from this repository is the warehouse.

1. SQL Server, any recent version. Create two databases: one for the source tables, one for the warehouse (`final_project_DEPI_dwh` in the scripts).
2. Get the source data in. Either run the two scripts in `python/` (generate the CSVs, then load them into SQL Server; `python/README.md` covers it), or load your own copy of the 11 tables. The dataset itself is not in this repository.
3. Run `sql/02_dwh_schema.sql` in the warehouse database. It creates and populates `dim_calendar` first, then the dimensions, then the facts.

   One caution: both files are working scripts, not a tidy migration. They carry the queries used while building the model, and near the end of `02_dwh_schema.sql` there is an `UPDATE` and an `INSERT`/`DELETE` on `addresses` that were used to test SCD Type 2. Run the script against a copy of the source database, or skip those statements, or the test rows will land in your source data.
4. Run `sql/03_load_dim_payments.sql` to fill `dim_payments`, the dimension no Talend job loads. It reads the source `payments` table and is safe to re-run.
5. Check `SELECT TOP 10 * FROM dim_calendar ORDER BY FullDate` and confirm `DateKey` is `20251201`-shaped for 1 December 2025.

The ETL step is documented rather than runnable from the warehouse scripts alone, because the Talend exports are not in the repository yet: the master job runs the four dimension jobs, then the three fact jobs, in that order. To run that on a schedule, start Airflow with the files in `airflow/`, which is covered in `airflow/README.md`.

## Team

**Ahmed Mansour** (team lead), Rania Ashour, Mina Hany, Abdelrahman Hossam, Rehab Hassan, Jehana Alhawary, Ali Ghoneim.

DEPI capstone project, December 2025.
