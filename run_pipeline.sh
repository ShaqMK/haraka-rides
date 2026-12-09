#!/usr/bin/env bash
# Rebuild the whole Haraka Rides database from the raw CSVs.
# Usage (from the repository root):
#   createdb haraka
#   ./run_pipeline.sh haraka
set -euo pipefail

DB="${1:-haraka}"
cd "$(dirname "$0")"

run() {
    echo "==> $1"
    psql -X -q -v ON_ERROR_STOP=1 -d "$DB" -f "$1" > /dev/null
}

run sql/01_staging.sql
run sql/03_standardise_staging.sql
run sql/04_schema.sql
run sql/05_load_clean_tables.sql

echo
echo "Clean tables loaded. Capstone result:"
psql -X -d "$DB" -f sql/07_capstone_profitability.sql
