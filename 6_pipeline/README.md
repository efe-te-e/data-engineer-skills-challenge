# 6. Coding automation

![Pipeline DAGs](pipeline_dag.png)

*Figure: the bootstrap and incremental task DAGs, including the audit-clone gate.*

Automates loading + transformation end to end, in two forms that run the
same underlying steps:

- **`orchestration_bootstrap.sql`** — a Snowflake task DAG: the one-time
  full load + full-refresh build, gated by a zero-copy audit clone.
  Correct exactly once.
- **`orchestration_incremental.sql`** — the steady-state Snowflake task
  DAG: append-only `COPY INTO` + a plain (non-full-refresh) `dbt build`,
  so the incremental `MERGE` models update marts in place. Suspends the
  bootstrap DAG's tasks first, since the two disagree about whether `RAW`
  accumulates.
- **`run_pipeline.sh`** — the same bootstrap pipeline, runnable from any
  shell (local machine, CI job, cron, an Airflow `BashOperator`) rather
  than only as native Snowflake tasks.

## Using the YAML metadata to drive validation

The pipeline doesn't duplicate data-quality logic in the orchestration
layer — it leans entirely on the dbt project (Section 4) and the metadata
in `marts.yml`/`sources.yml`:

- `dbt source freshness` (checked against `sources.yml`'s
  `loaded_at_field`/`freshness` config) fails the run if `RAW` hasn't been
  refreshed recently enough, before a stale load is ever built on top of.
- `dbt build` runs every `not_null` / `unique` / `relationships` /
  `accepted_values` test declared in `marts.yml` as part of the same
  command that builds the models — there's no separate "validation step"
  to remember to run.
- Contract enforcement (`config: {contract: {enforced: true}}` in
  `marts.yml`) means a schema drift fails the build at the model that
  declares it, which is itself a form of validation driven straight from
  the YAML.

## Logging and retries

- **`run_pipeline.sh`** tees all output to `logs/run_<timestamp>.log` via
  `exec > >(tee -a ...)`, so every run leaves a timestamped, append-only
  record without needing a separate logging framework.
- **`retry()`** wraps only the network-dependent step (the Snowflake CLI
  call) — up to 3 attempts with backoff (2s/4s/8s) — since a transient
  network blip is worth retrying automatically. The `dbt build` step is
  **not** retried: a failing test is a real signal about the data, and
  silently retrying it until it happens to pass would defeat the point of
  testing at all. On a build failure, the script drops the audit clone and
  exits non-zero rather than leaving a half-finished clone lying around.
- `set -euo pipefail` means any unhandled failure anywhere in the script
  stops the run immediately — the shell-script equivalent of the Snowflake
  DAG's "a child task only runs if its predecessor succeeded".
- Snowflake tasks have their own built-in retry/alerting (`TASK_HISTORY`,
  email notifications on failure) — `run_pipeline.sh` exists for
  environments that don't have Snowflake tasks available at all, not to
  duplicate that mechanism.

## Running it

**Locally:**
```bash
export SNOWFLAKE_ACCOUNT=... SNOWFLAKE_USER=... \
       SNOWFLAKE_PRIVATE_KEY_PATH=$HOME/.snowflake/keys/snowflake_key.p8
./run_pipeline.sh
# tail -f logs/run_<timestamp>.log in another terminal to follow along
```

**In a deployment environment (e.g. Airflow):**
```python
# a BashOperator pointed at the same script, or equivalently:
BashOperator(
    task_id="sales_platform_pipeline",
    bash_command="./run_pipeline.sh",
    env={
        "SNOWFLAKE_ACCOUNT": "{{ var.value.snowflake_account }}",
        "SNOWFLAKE_USER": "{{ var.value.snowflake_user }}",
        "SNOWFLAKE_PRIVATE_KEY_PATH": "/etc/secrets/snowflake_key.p8",
    },
    retries=2,              # Airflow-level retry on top of the script's own
    retry_delay=timedelta(minutes=5),
)
```

**As native Snowflake tasks** (no external scheduler needed at all):
```sql
snow sql -c default -f orchestration_bootstrap.sql     -- first run only
snow sql -c default -f orchestration_incremental.sql   -- every run after
```


## Notes

- The pipeline is built two ways on purpose: as native Snowflake tasks, which need no external scheduler at all, and as a plain shell script for anywhere without Snowflake tasks available - a CI job, a cron box, or an Airflow step calling the same script.

- Logging happens automatically: everything written to stdout is also tee'd to a timestamped log file, so every run leaves a record with no separate logging setup required.

- Retries apply only to the network-dependent step (the Snowflake CLI call) - a few attempts with a short backoff, since a network blip is worth retrying. The dbt build itself is deliberately not retried: a failing data-quality test is real information about the data, and retrying it until it happens to pass would defeat the purpose of testing.

- Validation reuses the same YAML metadata from Section 4 rather than duplicating rules in the pipeline: dbt build already runs every not_null / unique / relationships / accepted_values test declared in marts.yml, and dbt source freshness checks the SLA from sources.yml - so driving validation from the YAML isn't a separate step, it's simply what dbt build already does.

- The same “build in a clone first” safety net from Sections 2.4 and 3 carries through here as well: both DAGs test everything in a disposable copy before it's allowed anywhere near the real tables.

## Alternatives considered

The task DAGs above clone the whole database for the audit build and
drop it afterward. Two other orchestration paths were weighed:

- **Schema-level clone + swap, instead of database-level clone + rebuild.**
  `CREATE SCHEMA ... CLONE` only the `ANALYTICS` schema, build and test
  into that clone, then `ALTER SCHEMA ... SWAP WITH` the real one — a
  metadata-only operation. This is cheaper than cloning the whole
  database (`RAW` doesn't need re-cloning just to re-test `ANALYTICS`)
  and avoids the cross-database `dbt_project` target juggling the main
  design needs (`SALES_PLATFORM_AUDIT.ANALYTICS.DBT_SALES` vs
  `SALES_PLATFORM.ANALYTICS.DBT_SALES`). The trade-off is that a schema
  swap only protects `ANALYTICS` — a bad load into `RAW` itself isn't
  caught by this gate the way a full-database clone catches it. See
  `alternative_schema_swap.sql`.

- **dbt Cloud / GitHub Actions instead of Snowflake Tasks.** Snowflake
  Tasks keep the whole DAG inside the warehouse with nothing external to
  run, which is a reasonable fit here. A shop that's already standardized
  on dbt Cloud or a CI system would more commonly schedule the same
  `dbt build` through a dbt Cloud job or a GitHub Actions cron workflow
  instead — same build, but with dbt's own run history, Slack
  notifications, and PR-triggered CI runs for free, at the cost of an
  external dependency this project doesn't otherwise have. See
  `alternative_github_actions.yml`.
