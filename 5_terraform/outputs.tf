output "database_name" {
  value = snowflake_database.sales_platform.name
}

output "landing_bucket" {
  value = google_storage_bucket.sales_landing.name
}

output "snowflake_sa_for_bucket_grant" {
  description = "Run gcp_grant.sh (Section 3.2) with this value after the first apply -- Snowflake only mints this identity once the storage integration exists, so the IAM grant on the bucket is a deliberate manual step between applies, not something this plan can do in one pass."
  value       = snowflake_storage_integration.gcs_landing.storage_gcp_service_account
}

output "warehouse_name" {
  value = snowflake_warehouse.compute.name
}
