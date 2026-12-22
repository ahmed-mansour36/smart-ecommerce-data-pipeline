"""Airflow orchestration for the Smart E-Commerce Data Pipeline.

Talend does the transformation work. This DAG decides when it runs and in what
order. Eight Talend jobs sit behind it: four dimension jobs, three fact jobs,
and one master job that chains the other seven inside Talend.

Why the dimensions have to land before the facts
------------------------------------------------
Every fact row carries surrogate keys (`customer_sk`, `product_sk`,
`shipping_sk`, `payment_sk`) that exist only after the dimension job has run. A
fact job resolves those keys with a lookup in its `tMap`, so a fact load that
starts before the dimensions finish writes rows with null keys, or with keys
pointing at a version the dimension has since retired. That second case is the
reason the order is not merely cosmetic: `dim_customers` and `dim_products`
keep one row per version, and the fact has to reference the current one. So the
three fact tasks depend on all four dimension tasks, not on the clock.

Two run modes
-------------
`run_mode="jobs"` (default) runs the seven jobs as separate tasks: four
dimensions, then three facts. One log and one retry per job.

`run_mode="master"` runs the single master job instead, which chains
`tRunJob_1` through `tRunJob_7` on `OnSubjobOk` and runs the jobs sequentially
inside Talend. Use it to reproduce the project's own orchestration.

The modes are exclusive on purpose. The master job already runs all seven, so
running it after the individual tasks would load every fact table twice.
"""

from __future__ import annotations

import os
from datetime import datetime, timedelta

from airflow import DAG
from airflow.models.param import Param
from airflow.operators.bash import BashOperator
from airflow.operators.python import ShortCircuitOperator

DAG_ID = "ecommerce_pipeline"

# Where the built Talend jobs live on the worker. Building a job in Talend
# Studio produces one folder per job with a launcher script inside it.
TALEND_JOB_DIR = os.environ.get("TALEND_JOB_DIR") or "/opt/talend/jobs"
TALEND_CONTEXT = os.environ.get("TALEND_CONTEXT") or "Prod"
LAUNCHER_TEMPLATE = (
    os.environ.get("TALEND_LAUNCHER_TEMPLATE") or "{job_dir}/{job}/{job}_run.sh"
)
# Optional extra `--context_param key=value` pairs, space separated, for things
# that change per environment and do not belong in the DAG source.
EXTRA_CONTEXT_PARAMS = os.environ.get("TALEND_EXTRA_CONTEXT_PARAMS") or ""

DIMENSION_JOBS = [
    "Job_Dim_Customers",
    "Job_Dim_Products",
    "Job_Dim_Calendar",
    "Job_Dim_Shipping",
]

FACT_JOBS = [
    "Job_Fact_OrderLines",
    "Job_Fact_Reviews",
    "Job_Fact_Inventory",
]

MASTER_JOB = "Job_Master"


def talend_command(job: str) -> str:
    """Shell command that runs one built Talend job.

    The generated launcher takes `--context <name>` and reads that context file
    from inside the job folder, so the SQL Server connection details stay on the
    worker and never appear in this file or on the command line.
    """
    launcher = LAUNCHER_TEMPLATE.format(job_dir=TALEND_JOB_DIR, job=job)
    extra = f" {EXTRA_CONTEXT_PARAMS}" if EXTRA_CONTEXT_PARAMS else ""
    return (
        "set -euo pipefail\n"
        f'launcher="{launcher}"\n'
        'if [ ! -f "$launcher" ]; then\n'
        '  echo "Talend launcher not found: $launcher" >&2\n'
        '  echo "Build the job in Talend Studio, or point TALEND_JOB_DIR /'
        ' TALEND_LAUNCHER_TEMPLATE at it." >&2\n'
        "  exit 2\n"
        "fi\n"
        'echo "running $launcher"\n'
        f'"$launcher" --context "{TALEND_CONTEXT}"{extra}\n'
    )


def run_mode_is(expected: str):
    """Short-circuit callable: true only when the run is in `expected` mode."""

    def _check(**context) -> bool:
        mode = context["params"].get("run_mode", "jobs")
        if mode != expected:
            print(f"run_mode is '{mode}', skipping the '{expected}' branch")
            return False
        return True

    return _check


default_args = {
    "owner": "data-engineering",
    "retries": 2,
    "retry_delay": timedelta(minutes=1),
    "execution_timeout": timedelta(minutes=15),
}

with DAG(
    dag_id=DAG_ID,
    description=(
        "Talend ETL for the Smart E-Commerce Data Pipeline: four dimensions, "
        "then three fact tables."
    ),
    doc_md=__doc__,
    start_date=datetime(2025, 12, 1),
    schedule="*/5 * * * *",
    catchup=False,
    max_active_runs=1,
    dagrun_timeout=timedelta(minutes=30),
    default_args=default_args,
    params={
        "run_mode": Param(
            "jobs",
            type="string",
            enum=["jobs", "master"],
            description=(
                "'jobs' runs the seven jobs as separate tasks. 'master' runs "
                "the single master job that chains all seven inside Talend."
            ),
        )
    },
    tags=["ecommerce", "talend", "warehouse"],
) as dag:

    run_individual_jobs = ShortCircuitOperator(
        task_id="run_individual_jobs",
        python_callable=run_mode_is("jobs"),
        doc_md="Skips the per-job branch when `run_mode` is `master`.",
    )

    run_via_master = ShortCircuitOperator(
        task_id="run_via_master",
        python_callable=run_mode_is("master"),
        doc_md="Skips the master-job branch when `run_mode` is `jobs`.",
    )

    dimension_tasks = []
    for job in DIMENSION_JOBS:
        task = BashOperator(
            task_id=job.replace("Job_", "").lower(),
            bash_command=talend_command(job),
            doc_md=(
                f"Runs `{job}`. Loads a dimension with SCD Type 2: changed "
                "records get a new version, the old one is retired."
            ),
        )
        run_individual_jobs >> task
        dimension_tasks.append(task)

    for job in FACT_JOBS:
        task = BashOperator(
            task_id=job.replace("Job_", "").lower(),
            bash_command=talend_command(job),
            doc_md=(
                f"Runs `{job}`. Resolves dimension surrogate keys in a `tMap` "
                "lookup, so it waits for every dimension task."
            ),
        )
        for dimension_task in dimension_tasks:
            dimension_task >> task

    master_task = BashOperator(
        task_id="master_job",
        bash_command=talend_command(MASTER_JOB),
        execution_timeout=timedelta(minutes=20),
        doc_md=(
            f"Runs `{MASTER_JOB}`, which chains `tRunJob_1` to `tRunJob_7` on "
            "`OnSubjobOk`: dimensions first, facts after."
        ),
    )
    run_via_master >> master_task
