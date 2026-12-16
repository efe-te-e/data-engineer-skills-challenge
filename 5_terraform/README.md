# 5. Infrastructure as Code (bonus)

A representative subset: the GCS landing bucket, the Snowflake database,
schemas, warehouse, a role for unmasked PII access, and the storage
integration linking the two. **Plan-only in this repo — never applied.**

## What's managed by Terraform vs by the data pipeline

| Managed by Terraform | Managed by the pipeline (dbt / orchestration) |
|---|---|
| Database, schemas, warehouse, roles, grants | Tables, views, their columns |
| Storage integration object | The actual `COPY INTO` loads |
| GCS bucket + lifecycle policy | File uploads into the bucket |
| — | dbt models, snapshots, tests |

The dividing line: Terraform owns things that exist whether or not any
data has ever been loaded (the warehouse exists even on day zero).
Everything whose shape depends on the data itself — tables, their columns,
their row-level content — is dbt's job, because dbt's contracts and tests
are what actually keep that in sync with the YAML metadata (Section 4.2);
Terraform has no equivalent mechanism for a table schema that changes
every time a model changes.

## Variables, outputs, environment separation

- `variables.tf` — `environment` (`dev`/`prod`, validated), GCP
  project/region, Snowflake account, warehouse size, Time Travel
  retention. No variable holds a credential.
- `outputs.tf` — database/bucket/warehouse names, and the Snowflake-minted
  service account email that `gcp_grant.sh` (Section 3.2) needs for the
  IAM grant — deliberately *not* automated into this same plan, since that
  identity only exists after the storage integration is created, and
  wiring a cross-provider IAM grant to a value only known post-apply would
  need a second, separately-reviewed apply anyway.
- `envs/dev.tfvars` / `envs/prod.tfvars` — one file per environment,
  applied with `-var-file`. Dev gets 1-day Time Travel retention and an
  `XSMALL` warehouse; prod gets 90 days and a larger default size.

## State management

A GCS backend (`versions.tf`), one state bucket per environment via
`-backend-config="bucket=<env>-tfstate"` at `terraform init` time — so
`dev` and `prod` state can never collide, and there's no risk of a `dev`
apply reading (or worse, locking) `prod`'s state file. GCS backends
support native state locking, so two concurrent applies against the same
environment fail loudly instead of corrupting state.

## Secrets

None live in this repo or in any `.tf`/`.tfvars` file. The Snowflake and
Google providers both authenticate purely from environment variables
(`SNOWFLAKE_PRIVATE_KEY_PATH`, `GOOGLE_APPLICATION_CREDENTIALS`) that are
injected by whatever runs `terraform apply` (a CI/CD runner's secret
store, or a developer's local environment) — never written to a variable
or committed to version control.

## How to plan, review, test, and apply this safely

1. **`terraform init -backend-config="bucket=<env>-tfstate"`** — once per
   environment, points the backend at the right state bucket.
2. **`terraform validate`** — catches syntax errors before anything talks
   to a real provider.
3. **`terraform plan -var-file=envs/dev.tfvars`** — review every proposed
   create/change/destroy by hand. A `destroy` on anything other than a
   genuinely disposable dev resource is a stop-and-ask moment, not an
   auto-approve.
4. **Test in `dev` first, always.** Nothing in `prod.tfvars` gets applied
   without the equivalent change having gone through `dev.tfvars`
   successfully.
5. **`terraform apply -var-file=envs/<env>.tfvars`** — require a second
   person's review of the plan output before this step in `prod`
   (`-auto-approve` is never used in `prod`).
6. **After the first apply**, run `gcp_grant.sh` with the
   `snowflake_sa_for_bucket_grant` output — the one deliberately-manual
   step between Terraform and the data pipeline being live end to end.


## Notes

- This is plan-only - none of it has been applied against a real account. It's the representative subset the prompt asks for: bucket, database, schemas, warehouse, roles, and the storage integration.

- What Terraform owns versus what the pipeline owns: Terraform manages things that exist independent of whether any data has been loaded - the warehouse, the database, the schemas. Anything whose shape depends on the data itself (actual tables, their columns) is dbt's responsibility, since dbt's tests and contracts are what keep that honest - Terraform has no equivalent for “this table's columns changed, fail the build”.

- Environments are separated with one .tfvars file per environment (dev/prod), each pointing at its own Terraform state, so a change in dev can never touch - or lock - prod's state.

- Secrets never appear in any .tf file. Both the Snowflake and Google providers authenticate via environment variables set by whatever runs terraform apply, never a value typed into a variable or committed anywhere.

- Applying it safely follows init → validate → plan (reading the plan output line by line) → apply in dev first → apply in prod only with a second person's sign-off and never with auto-approve.
