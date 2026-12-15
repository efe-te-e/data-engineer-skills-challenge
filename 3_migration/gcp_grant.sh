#!/usr/bin/env bash
# 3.2 Architecture — GCP side, stage 2: grant the Snowflake-generated
# service account read access to the landing bucket.
#
# Run gcp_setup.sh and the Snowflake CREATE STORAGE INTEGRATION (in
# snowflake_external_stage.sql) first -- this script needs the service
# account identity Snowflake mints when the integration is created.

set -euo pipefail

PROJECT_ID="${PROJECT_ID:?set PROJECT_ID}"
BUCKET="gs://sales-landing-${PROJECT_ID}"
SA_EMAIL="${SNOWFLAKE_SA_EMAIL:?run DESC STORAGE INTEGRATION in Snowflake and set SNOWFLAKE_SA_EMAIL}"

echo "Granting ${SA_EMAIL} read access to ${BUCKET}..."
gcloud storage buckets add-iam-policy-binding "${BUCKET}" \
    --member="serviceAccount:${SA_EMAIL}" \
    --role="roles/storage.objectViewer"

echo "Done. Credentials: there aren't any -- access is this IAM binding,"
echo "nothing to rotate and nothing to leak through a repo."
