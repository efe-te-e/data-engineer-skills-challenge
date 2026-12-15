# Data Engineer Skills Challenge

My own solution to the challenge — SQL, Snowflake schema/loading/optimization,
a GCP→Snowflake migration design, data modelling and metadata, and (bonus)
Terraform and pipeline automation.

This repo is built independently rather than adapted from any other
candidate's submission. Where a design decision was informed by researching
how a similar pipeline is commonly built (e.g. Snowflake external stages,
dbt incremental models), that's noted inline in the relevant file.

## Structure

Folders and files are numbered to match the challenge's own section numbers.

| Path | Challenge section | Status |
|---|---|---|
| `1_sql/1.1_employee_hierarchy.sql` | 1.1 | Done |
| `1_sql/1.2_orders_without_payments.sql` | 1.2 | Done |
| `2_snowflake/2.1_schema.sql` | 2.1 | Done |
| `2_snowflake/2.2_load_raw.sql`, `2.2_staging_validation.sql` | 2.2 | Done |
| `2_snowflake/2.3_optimized_queries.sql` | 2.3 | Done |
| `2_snowflake/2.4_snowflake_features.md` | 2.4 | Done |
| `3_migration/` (design & diagram) | 3.1–3.3 | Not started |
| `4_data_modelling/` (dbt project: staging/marts/snapshot/tests/metadata) | 4.1–4.2 | Not started |
| `4_data_modelling/` (data product README) | 4.3 | Not started |
| `5_terraform/` (bonus) | 5 | Not started |
| `6_pipeline/` (orchestration / automation) | 6 | Not started |

Sections are added here as each is finalized, rather than scaffolded ahead
of time with placeholder content.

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
  sizing — see `docs/2.4_snowflake_features.md`.
