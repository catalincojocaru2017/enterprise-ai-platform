"""Build the data product "support insights" every morning.

file -> raw_files -> staging (Dataform) -> topics (language model) -> product (Dataform) -> quality scan

Airflow decides when and in which order. The work happens in BigQuery, Dataform and the model:
no data passes through an Airflow worker, except short texts for the model.
"""
import os
from datetime import datetime, timedelta

from airflow.providers.google.cloud.operators.dataform import (
    DataformCreateCompilationResultOperator,
    DataformCreateWorkflowInvocationOperator,
)
from airflow.providers.google.cloud.operators.dataplex import DataplexRunDataQualityScanOperator
from airflow.providers.google.cloud.sensors.gcs import GCSObjectExistenceSensor
from airflow.providers.google.cloud.transfers.gcs_to_bigquery import GCSToBigQueryOperator
from airflow.sdk import dag, task

PROJECT = os.environ.get("PLATFORM_PROJECT", "local")
REGION = os.environ.get("PLATFORM_REGION", "europe-west4")
BUCKET = os.environ.get("LANDING_BUCKET", "local")
RELEASE = os.environ.get("DATAFORM_RELEASE", "projects/local/locations/x/repositories/platform/releaseConfigs/live")
SCANS = [s for s in os.environ.get("QUALITY_SCANS", "").split(",") if s]


@dag(
    schedule="0 5 * * *",
    start_date=datetime(2026, 1, 1),
    catchup=False,
    max_active_runs=1,          # two runs would label the same tickets twice
    tags=["support-insights"],
    default_args={
        "owner": "support-data",
        "retries": 2,
        "retry_delay": timedelta(minutes=5),
        "execution_timeout": timedelta(hours=1),
    },
    doc_md=__doc__ + "\nPlaybook: docs/rca/14-airflow-task.md\n",
)
def support_insights():
    # Deferrable: while it waits, it uses no worker slot.
    wait = GCSObjectExistenceSensor(
        task_id="wait_for_products", bucket=BUCKET, object="products/{{ ds }}.csv",
        deferrable=True, timeout=3 * 3600, execution_timeout=timedelta(hours=4), retries=0,
    )
    load = GCSToBigQueryOperator(
        task_id="load_products", bucket=BUCKET, source_objects=["products/{{ ds }}.csv"],
        destination_project_dataset_table=f"{PROJECT}.raw_files.products", project_id=PROJECT, location=REGION,
        source_format="CSV", skip_leading_rows=1, autodetect=False,     # guessing types works until the day it does not
        schema_fields=[{"name": n, "type": "STRING", "mode": m} for n, m in
                       (("product_code", "REQUIRED"), ("product_name", "REQUIRED"), ("category", "NULLABLE"))],
        write_disposition="WRITE_TRUNCATE",     # running it again gives the same table
    )
    compile_release = DataformCreateCompilationResultOperator(
        task_id="compile_release", project_id=PROJECT, region=REGION, repository_id="platform",
        compilation_result={"release_config": RELEASE},
    )

    def transform(tag):
        return DataformCreateWorkflowInvocationOperator(
            task_id=f"build_{tag}", project_id=PROJECT, region=REGION, repository_id="platform",
            workflow_invocation={
                "compilation_result": "{{ ti.xcom_pull(task_ids='compile_release')['name'] }}",
                "invocation_config": {"included_tags": [tag],
                                      "service_account": f"dataform-runner@{PROJECT}.iam.gserviceaccount.com"},
            },
        )

    @task
    def label_topics():
        from google.cloud import secretmanager
        from support import labels
        url = os.environ.get("LLM_URL", "")
        key = ""
        if url:
            name = f"projects/{PROJECT}/secrets/vllm-api-key/versions/latest"
            key = secretmanager.SecretManagerServiceClient().access_secret_version(name=name).payload.data.decode()
        return labels.run(PROJECT, REGION, url, key, host=os.environ.get("LLM_HOST", "chat-llm.ai.lab.internal"))

    product = transform("product")
    wait >> load >> compile_release >> transform("staging") >> label_topics() >> product
    for scan in SCANS:
        product >> DataplexRunDataQualityScanOperator(
            task_id="check_" + scan.replace("-", "_"), project_id=PROJECT, region=REGION, data_scan_id=scan,
            fail_on_dq_failure=True,            # a broken promise turns the run red, before consumers notice
        )


support_insights()
