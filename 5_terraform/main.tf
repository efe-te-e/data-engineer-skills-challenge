provider "snowflake" {
  # Authenticates via SNOWFLAKE_ACCOUNT / SNOWFLAKE_USER /
  # SNOWFLAKE_PRIVATE_KEY_PATH environment variables -- never a literal
  # password or key here.
}

provider "google" {
  project = var.gcp_project_id
  region  = var.gcp_region
  # Authenticates via GOOGLE_APPLICATION_CREDENTIALS -- not a key in this file.
}

locals {
  db_name = var.environment == "prod" ? "SALES_PLATFORM" : "SALES_PLATFORM_${upper(var.environment)}"
}

# -- GCP: the landing bucket -------------------------------------------------

resource "google_storage_bucket" "sales_landing" {
  name                        = "sales-landing-${var.environment}-${var.gcp_project_id}"
  location                    = var.gcp_region
  uniform_bucket_level_access = true
  force_destroy               = var.environment != "prod"

  lifecycle_rule {
    condition { age = 90 }
    action { type = "Delete" }
  }
}

# -- Snowflake: database / schemas / warehouse / roles ----------------------

resource "snowflake_database" "sales_platform" {
  name    = local.db_name
  comment = "Sales star schema -- managed by Terraform (${var.environment})"
}

resource "snowflake_schema" "raw" {
  database = snowflake_database.sales_platform.name
  name     = "RAW"
}

resource "snowflake_schema" "staging" {
  database = snowflake_database.sales_platform.name
  name     = "STAGING"
}

resource "snowflake_schema" "analytics" {
  database            = snowflake_database.sales_platform.name
  name                 = "ANALYTICS"
  data_retention_days = var.data_retention_days
}

resource "snowflake_warehouse" "compute" {
  name           = "COMPUTE_WH_${upper(var.environment)}"
  warehouse_size = var.warehouse_size
  auto_suspend   = 60
  auto_resume    = true
}

resource "snowflake_role" "pii_reader" {
  name    = "PII_READER_${upper(var.environment)}"
  comment = "Can see unmasked DIM_CUSTOMERS.EMAIL."
}

resource "snowflake_grant_privileges_to_role" "pii_reader_select" {
  role_name  = snowflake_role.pii_reader.name
  privileges = ["SELECT"]
  on_schema_object {
    future {
      object_type_plural = "TABLES"
      in_schema           = "${snowflake_database.sales_platform.name}.${snowflake_schema.analytics.name}"
    }
  }
}

# -- GCP <-> Snowflake: storage integration ----------------------------------

resource "snowflake_storage_integration" "gcs_landing" {
  name    = "GCS_LANDING_INTEGRATION_${upper(var.environment)}"
  type    = "EXTERNAL_STAGE"
  enabled = true

  storage_provider          = "GCS"
  storage_allowed_locations = ["gcs://${google_storage_bucket.sales_landing.name}/sales/"]
}

# The IAM grant to the service account Snowflake mints for the integration
# above is NOT managed here -- it needs a value (the generated service
# account email) that only exists after apply, and Terraform can't express
# "read an attribute, then grant IAM to it" cleanly across providers in one
# plan without a second apply. That grant stays in gcp_grant.sh
# (Section 3.2) as a deliberate, documented manual step between applies.
