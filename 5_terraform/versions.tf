terraform {
  required_version = ">= 1.6.0"

  required_providers {
    snowflake = {
      source  = "snowflakedb/snowflake"
      version = "~> 0.95"
    }
    google = {
      source  = "hashicorp/google"
      version = "~> 5.40"
    }
  }

  # State: a GCS backend, one bucket per environment via -backend-config at
  # `terraform init` time, so dev and prod state never collide and neither
  # is accidentally applied against the other's resources.
  backend "gcs" {
    # bucket = set via -backend-config="bucket=<env>-tfstate" at init time
    prefix = "sales-dw"
  }
}
