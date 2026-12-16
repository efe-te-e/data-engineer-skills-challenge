# Data Engineer Skills Challenge

My solution to the challenge — SQL, Snowflake schema/loading/optimization,
a GCP→Snowflake migration design, data modelling and metadata, and (bonus)
Terraform and pipeline automation.

## Structure

Folders and files are numbered to match the challenge's own section numbers.

| Path | Challenge section |
|---|---|
| `1_sql/1.1_employee_hierarchy.sql` | 1.1 |
| `1_sql/1.2_orders_without_payments.sql` | 1.2 |
| `2_snowflake/2.1_schema.sql` | 2.1 |
| `2_snowflake/2.2_load_raw.sql`, `2.2_staging_validation.sql` | 2.2 |
| `2_snowflake/2.3_optimized_queries.sql` | 2.3 |
| `2_snowflake/2.4_snowflake_features.md` | 2.4 |
| `3_migration/3.1_migration_approach.md` | 3.1 |
| `3_migration/3.2_architecture.md`, `architecture.mmd`, `gcp_setup.sh`, `gcp_grant.sh`, `snowflake_external_stage.sql` | 3.2 |
| `3_migration/alternatives.sql` | alternative approaches considered for 3.2 (external table, fail-fast validation, tag-based masking) |
| `3_migration/3.3_migration_validation.md` | 3.3 |
| `4_data_modelling/4.1_modelling.md` | 4.1 |
| `4_data_modelling/alternative_scd2_dynamic_table.sql` | alternative to the dbt snapshot: SCD2 as a Snowflake Dynamic Table |
| `4_data_modelling/4.2_metadata.md`, `dbt/models/marts/marts.yml`, `dbt/models/staging/sources.yml` | 4.2 |
| `4_data_modelling/4.3_data_product_readme.md` | 4.3 |
| `4_data_modelling/dbt/` | the dbt project backing 4.1–4.3: staging views, marts, an SCD2 snapshot |
| `5_terraform/` | 5 (bonus) |
| `6_pipeline/` | 6 |
| `6_pipeline/alternative_schema_swap.sql`, `alternative_github_actions.yml` | alternative approaches considered for 6 (schema-level clone/swap, GitHub Actions/dbt Cloud orchestration) |

## 1. SQL

Two standalone queries — see `1_sql/`. 1.1 is a recursive hierarchy query over
`Employees(EmployeeID, Name, ManagerID)`; 1.2 finds customers with orders but
no payments.

## 2. Snowflake implementation exercise

- **2.1** — star schema DDL: `FACT_SALES` plus `DIM_CUSTOMERS`,
  `DIM_PRODUCTS`, `DIM_DATES`. Uses `CREATE TABLE IF NOT EXISTS` throughout
  (never `CREATE OR REPLACE`) so Time Travel and clone lineage survive, and
  clusters `FACT_SALES` by `DATE_KEY` for the volumes assumed in Section 3.
- **2.2** — lands all three source files as untyped `VARCHAR` in `RAW` (so a
  type error never fails the load), converts country names to ISO alpha-3
  with a Python UDF backed by `pycountry`'s ISO 3166 tables, and validates
  in a staging view that tags — rather than drops — anything that fails
  (bad ID, missing name, unmapped country).
- **2.3** — revenue by category, top-5 customers (aggregate-then-join), and
  a 12-month trend (date-range filter before the join, which is what the
  clustering key in 2.1 is there to keep effective at scale).
- **2.4** — Time Travel, zero-copy cloning, and per-workload warehouse
  sizing — see `2_snowflake/2.4_snowflake_features.md`.

## 3. Cloud migration and platform design

BigQuery + GCS → the Snowflake warehouse from Section 2, same region/cloud
so no egress charge. Phased approach (discovery → extraction → transfer →
loading → transformation → validation → cutover → rollback), incremental
loads via `COPY` load history + dbt `merge`, schema changes caught by dbt
contracts, late-arriving data resolved automatically through
`rejected_records`, retries via `ON_ERROR = CONTINUE` + idempotent
`COPY`. Credentials are a storage integration (an IAM binding, nothing
stored); PII is masked by role. Validation is row counts + `HASH_AGG`
reconciliation, with an explicit pass/fail cutover gate.

## 4. Data modelling, metadata, and data products

Grain/key/naming/SCD design in `4.1_modelling.md`; a working dbt project in
`dbt/` (3 staging views, 5 marts, an SCD2 snapshot on customers); full YAML
metadata (`marts.yml`/`sources.yml` — ownership, PII tagging, freshness
SLAs, tests) in `4.2_metadata.md`; a complete data-product README in
`4.3_data_product_readme.md`.

## 5. Infrastructure as Code (bonus)

A representative Terraform subset — GCS bucket, Snowflake database/
schemas/warehouse/roles, the storage integration — with per-environment
`.tfvars`, a GCS state backend (one bucket per environment), and no
credentials anywhere in the config. Plan-only, never applied. See
`5_terraform/README.md` for the plan/review/test/apply process.

## 6. Coding automation

Two Snowflake task DAGs (bootstrap full-refresh, and steady-state
incremental) plus a portable shell script (`run_pipeline.sh`) for
environments without native Snowflake tasks — both gated by building into
a zero-copy audit clone first and only publishing if the full dbt test
suite passes there. Logging via timestamped log files; retries around the
network-dependent step only (a failing data-quality test is never
retried). See `6_pipeline/README.md`.
