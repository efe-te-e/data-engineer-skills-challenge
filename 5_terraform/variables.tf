variable "environment" {
  description = "dev or prod -- used to name/tag every resource and pick warehouse sizing."
  type        = string
  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment must be \"dev\" or \"prod\"."
  }
}

variable "gcp_project_id" {
  description = "GCP project that owns the landing bucket."
  type        = string
}

variable "gcp_region" {
  description = "Must match the Snowflake account's region to avoid egress charges."
  type        = string
  default     = "us-east4"
}

variable "snowflake_account" {
  description = "Snowflake account identifier."
  type        = string
}

variable "warehouse_size" {
  description = "Default warehouse size. Start small; only raise per-environment if latency actually requires it."
  type        = string
  default     = "XSMALL"
}

variable "data_retention_days" {
  description = "Time Travel retention on the ANALYTICS schema. 90 in prod, lower in dev to control storage cost."
  type        = number
  default     = 7
}

# No variable for credentials: dbt/Terraform read them from the
# environment (SNOWFLAKE_PRIVATE_KEY_PATH, GOOGLE_APPLICATION_CREDENTIALS),
# never from a .tfvars file that could end up committed.
