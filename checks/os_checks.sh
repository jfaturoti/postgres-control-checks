#!/usr/bin/env bash
# os_checks.sh
# OS-level checks. Prints one line per exception: "<control-id><TAB><detail>".
# No output means every check passed.
set -uo pipefail

: "${BACKUP_DIR:?BACKUP_DIR must be set}"
: "${MAX_BACKUP_AGE_HOURS:=26}"
: "${PG_CONF_DIR:?PG_CONF_DIR must be set}"

# EX-OS-01: A non-empty backup newer than MAX_BACKUP_AGE_HOURS exists.
if [ ! -d "$BACKUP_DIR" ]; then
  printf 'EX-OS-01\tbackup directory missing: %s\n' "$BACKUP_DIR"
else
  recent=$(find "$BACKUP_DIR" -maxdepth 1 -type f \( -name '*.dump' -o -name '*.sql' \) \
             -size +0 -mmin "-$((MAX_BACKUP_AGE_HOURS * 60))" | head -n 1)
  if [ -z "$recent" ]; then
    printf 'EX-OS-01\tno non-empty backup newer than %s hours in %s\n' "$MAX_BACKUP_AGE_HOURS" "$BACKUP_DIR"
  fi
fi

# EX-OS-02: pg_hba.conf and postgresql.conf are owned by postgres with mode 600.
for f in pg_hba.conf postgresql.conf; do
  path="$PG_CONF_DIR/$f"
  if [ ! -e "$path" ]; then
    printf 'EX-OS-02\tmissing config file: %s\n' "$path"
    continue
  fi
  owner=$(stat -c '%U' "$path")
  mode=$(stat -c '%a' "$path")
  if [ "$owner" != "postgres" ] || [ "$mode" != "600" ]; then
    printf 'EX-OS-02\t%s is owned by %s with mode %s\n' "$path" "$owner" "$mode"
  fi
done
