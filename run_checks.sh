#!/usr/bin/env bash
# run_checks.sh
# Runs the database and OS checks, saves timestamped evidence, and exits 1
# if any check reports an exception or fails to run.
#
# Schedule it daily, for example from cron:
#   0 6 * * * /path/to/example-controls/run_checks.sh
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"

if [ ! -f "$HERE/config/example.env" ]; then
  echo "missing config/example.env (copy config/example.env.example and edit it)" >&2
  exit 2
fi
# shellcheck source=/dev/null
source "$HERE/config/example.env"

STAMP=$(date -u +%Y-%m-%dT%H%M%SZ)
EVID="$HERE/evidence/$STAMP"
if ! mkdir -p "$EVID" || [ ! -w "$EVID" ]; then
  echo "cannot write evidence folder: $EVID" >&2
  exit 2
fi

# Approved superuser and bypass-RLS roles, one per line, '#' comments allowed.
APPROVED=$(grep -v '^#' "$HERE/config/approved_superusers.txt" | grep -v '^[[:space:]]*$' | paste -sd, - || true)

{
  echo "run:  $STAMP"
  echo "host: $(hostname)"
  echo "user: $(whoami)"
} > "$EVID/run.txt"

# Database checks. ON_ERROR_STOP makes a failing query count as an error
# instead of silently passing, and it stops the rest of the run.
psql -X -A -t -F $'\t' -v ON_ERROR_STOP=1 -v approved="$APPROVED" \
  -f "$HERE/checks/db_checks.sql" > "$EVID/db_exceptions.tsv" 2> "$EVID/db_errors.txt"
DB_RC=$?
if [ "$DB_RC" -ne 0 ]; then
  echo "psql exited $DB_RC" >> "$EVID/db_errors.txt"
fi

# OS checks.
bash "$HERE/checks/os_checks.sh" > "$EVID/os_exceptions.tsv" 2> "$EVID/os_errors.txt"

cat "$EVID/db_exceptions.tsv" "$EVID/os_exceptions.tsv" > "$EVID/all_exceptions.tsv"
EXCEPTIONS=$(grep -c . "$EVID/all_exceptions.tsv" || true)
ERRORS=$(cat "$EVID/db_errors.txt" "$EVID/os_errors.txt" | grep -c . || true)

{
  echo "exceptions: $EXCEPTIONS"
  echo "script errors: $ERRORS"
} >> "$EVID/run.txt"

# Seal the evidence so later edits are detectable. Keep a copy of SHA256SUMS
# somewhere the runner cannot write to, or the seal only detects accidents.
(cd "$EVID" && sha256sum ./*.txt ./*.tsv > SHA256SUMS)

echo "evidence: $EVID"
echo "exceptions: $EXCEPTIONS, script errors: $ERRORS"

if [ "$EXCEPTIONS" -gt 0 ] || [ "$ERRORS" -gt 0 ]; then
  exit 1
fi
exit 0
