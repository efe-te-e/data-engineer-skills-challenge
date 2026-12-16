#!/usr/bin/env bash
# 6. Run the same bootstrap pipeline from a shell -- for local development
# and for any deployment environment without native Snowflake tasks
# (e.g. a CI job, an Airflow PythonOperator/BashOperator, a cron box).
#
# Usage:
#   SNOWFLAKE_ACCOUNT=... SNOWFLAKE_USER=... SNOWFLAKE_PRIVATE_KEY_PATH=... \
#       ./run_pipeline.sh
#
# Logs to logs/run_<timestamp>.log. Exits non-zero on the first failure
# (set -e), which is what makes `set -e` here the shell equivalent of the
# Snowflake task DAG's "a child task only runs if its predecessor
# succeeded" -- a failed step stops the pipeline before anything
# downstream (the audit build, the publish) runs.

set -euo pipefail

: "${SNOWFLAKE_ACCOUNT:?set SNOWFLAKE_ACCOUNT}"
: "${SNOWFLAKE_USER:?set SNOWFLAKE_USER}"
: "${SNOWFLAKE_PRIVATE_KEY_PATH:?set SNOWFLAKE_PRIVATE_KEY_PATH}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
LOG_DIR="$SCRIPT_DIR/logs"
TIMESTAMP="$(date -u +%Y%m%dT%H%M%SZ)"
LOG_FILE="$LOG_DIR/run_${TIMESTAMP}.log"
mkdir -p "$LOG_DIR"

# Everything after this line is tee'd to both stdout and the log file.
exec > >(tee -a "$LOG_FILE") 2>&1

echo "=== Pipeline run started: ${TIMESTAMP} ==="

# --- retry helper: up to 3 attempts, exponential-ish backoff (2s, 4s, 8s).
# Used for the network-dependent step (the Snowflake CLI call); not used
# for the dbt build itself, since a failing build is a real data-quality
# signal that should surface immediately, not be retried into silence.
retry() {
    local attempt=1 max_attempts=3 delay=2
    until "$@"; do
        if (( attempt == max_attempts )); then
            echo "FAILED after ${attempt} attempts: $*" >&2
            return 1
        fi
        echo "Attempt ${attempt} failed, retrying in ${delay}s: $*" >&2
        sleep "$delay"
        (( attempt++ ))
        (( delay *= 2 ))
    done
}

echo "--- Step 1/4: Land raw tables ---"
retry snow sql -c default -f "$ROOT_DIR/3_migration/snowflake_external_stage.sql"

echo "--- Step 2/4: Clone for audit ---"
snow sql -c default -q "CREATE OR REPLACE DATABASE SALES_PLATFORM_AUDIT CLONE SALES_PLATFORM;"

echo "--- Step 3/4: Build + test against the audit clone ---"
if ! snow dbt execute SALES_PLATFORM_AUDIT.ANALYTICS.DBT_SALES --args "build --full-refresh"; then
    echo "AUDIT BUILD FAILED -- production untouched. See dbt logs above." >&2
    snow sql -c default -q "DROP DATABASE IF EXISTS SALES_PLATFORM_AUDIT;"
    exit 1
fi

echo "--- Step 4/4: Publish (rebuild against production) ---"
snow dbt execute SALES_PLATFORM.ANALYTICS.DBT_SALES --args "build --full-refresh"
snow sql -c default -q "DROP DATABASE IF EXISTS SALES_PLATFORM_AUDIT;"

echo "=== Pipeline run finished successfully: $(date -u +%Y%m%dT%H%M%SZ) ==="
echo "Log: ${LOG_FILE}"
