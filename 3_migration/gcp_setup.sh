#!/usr/bin/env bash
# 3.2 Architecture — GCP side, stage 1: bucket + storage integration.
#
# Split into two scripts (this one, and the Snowflake-side SQL) because the
# IAM grant needs the service account identity that Snowflake only mints
# once the storage integration object exists. Run this first.

set -euo pipefail

PROJECT_ID="${PROJECT_ID:?set PROJECT_ID}"
BUCKET="gs://sales-landing-${PROJECT_ID}"
REGION="us-east4"   # same region as the Snowflake account (GCP_US_EAST4):
                     # no egress charge, no transfer service needed

echo "Creating landing bucket ${BUCKET} in ${REGION}..."
gcloud storage buckets create "${BUCKET}" \
    --project="${PROJECT_ID}" \
    --location="${REGION}" \
    --uniform-bucket-level-access

echo "Done. Next: upload files, then create the Snowflake storage integration"
echo "with STORAGE_ALLOWED_LOCATIONS pinned to ${BUCKET}/sales/, and run"
echo "gcp_grant.sh with the service account Snowflake returns."
