# Orchestration

Airflow runs the Talend jobs on a schedule. The transformation work stays in Talend; this layer only decides when each job runs and in what order.

```
airflow/
  dags/
    ecommerce_pipeline_dag.py   the DAG
  docker-compose.yaml           Airflow, scheduler and Postgres metadata database
  README.md                     this file
```

## What it does

`ecommerce_pipeline` runs every five minutes. It has three stages:

| Stage | Task | Talend job | What happens |
|---|---|---|---|
| 1 | `dim_customers` | `Job_Dim_Customers` | loads the customer dimension with SCD Type 2 |
| 1 | `dim_products` | `Job_Dim_Products` | loads the product dimension with SCD Type 2 |
| 1 | `dim_calendar` | `Job_Dim_Calendar` | tops up the date dimension |
| 1 | `dim_shipping` | `Job_Dim_Shipping` | loads the shipping dimension |
| 2 | `fact_orderlines` | `Job_Fact_OrderLines` | resolves dimension keys, writes order lines |
| 2 | `fact_reviews` | `Job_Fact_Reviews` | resolves dimension keys, writes reviews |
| 2 | `fact_inventory` | `Job_Fact_Inventory` | writes the inventory snapshot |

The four dimension tasks run in parallel because they write four different tables. Every fact task depends on all four, because a fact row carries `customer_sk`, `product_sk`, `shipping_sk` and `payment_sk`, and those keys only exist once the dimensions have landed. A fact load that overtakes a dimension writes null keys, or keys pointing at a version the SCD component has just retired.

Each task retries twice, one minute apart. `max_active_runs=1`, so a slow run delays the next one instead of overlapping it, and `catchup=False`, so starting Airflow after a week off does not queue a week of backfills.

### Two run modes

The DAG has one parameter, `run_mode`:

- `jobs` (default) runs the seven jobs as separate tasks, as in the table above. One log and one retry per job.
- `master` runs `Job_Master` instead, the job that chains `tRunJob_1` through `tRunJob_7` on `OnSubjobOk`. This is the orchestration the project itself used.

The two are exclusive. The master job already runs all seven, so running it after the individual tasks would load every fact table twice.

Trigger it by hand with a mode:

```bash
docker compose exec airflow-scheduler airflow dags trigger ecommerce_pipeline \
  --conf '{"run_mode": "master"}'
```

## Prerequisites

- Docker with Compose v2.
- The Talend jobs built and exported for Linux. Building in Talend Studio produces one folder per job with a launcher script inside it. If you built on Windows you have `_run.bat`; build for Linux or point `TALEND_LAUNCHER_TEMPLATE` at the launcher you do have.
- A SQL Server instance the container can reach. From inside the container, `localhost` is the container, not your machine. Use `host.docker.internal` (Docker Desktop) or the host's IP.

## Start it

```bash
cd airflow
export TALEND_HOST_JOB_DIR=/path/to/built/talend/jobs
docker compose up -d
docker compose logs airflow-init     # shows the admin user being created
```

Open http://localhost:8080, sign in as `airflow` / `airflow`, then unpause `ecommerce_pipeline`. Change that password before this runs anywhere but your laptop:

```bash
export _AIRFLOW_WWW_USER_PASSWORD='something-else'
docker compose down -v && docker compose up -d
```

## Environment variables

| Variable | Default | What it is |
|---|---|---|
| `TALEND_HOST_JOB_DIR` | `/opt/talend/jobs` | where the built Talend jobs are on your machine; mounted read-only into the containers at `/opt/talend/jobs` |
| `TALEND_CONTEXT` | `Prod` | which Talend context each job runs with (`--context`) |
| `TALEND_LAUNCHER_TEMPLATE` | `{job_dir}/{job}/{job}_run.sh` | path to the launcher inside each job folder. Set it in `airflow/.env` if your build names the script differently |
| `TALEND_EXTRA_CONTEXT_PARAMS` | empty | extra `--context_param key=value` pairs, space separated |
| `AIRFLOW_UID` | `50000` | the user the containers run as; on Linux set it to your own `id -u` so the logs folder stays writable |

## Where the credentials are

Not in this repository. Each Talend job's context file holds the SQL Server connection and lives with the job on the worker, which is why the DAG passes `--context Prod` and nothing else. The Postgres password in `docker-compose.yaml` belongs to the Airflow metadata database this compose project creates, not to any account of yours.

## Troubleshooting

**`Talend launcher not found`** - the task exits with code 2 and prints the path it tried. Either `TALEND_HOST_JOB_DIR` points somewhere without the built jobs, or the launcher inside the job folder has another name, so set `TALEND_LAUNCHER_TEMPLATE`.

**`--context Prod` fails** - the job was built with a different context group name. Set `TALEND_CONTEXT` to the one in the job, or leave it out and let the job use its default.

**Connection refused to SQL Server** - the container cannot see `localhost` as your machine. Use `host.docker.internal`, and make sure TCP/IP is enabled on the SQL Server instance.

**A task succeeded but the warehouse is empty** - read the task log. The launcher prints the job's own output, which is where a `tDBSCD` reject or a `tMap` lookup miss shows up.
