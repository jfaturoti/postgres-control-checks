# postgres-control-checks

An example of automated database control checks for PostgreSQL. A scheduled
runner executes a set of read-only checks, saves timestamped evidence for each
run, and exits non-zero when a check finds an exception or fails to run.

This is an original example built from general PostgreSQL and Bash patterns.
All names, hosts, and roles are placeholders.

## Layout

```
run_checks.sh                   runs everything, saves evidence, exits 1 on any exception or error
checks/db_checks.sql            EX-DB-01..08, one SELECT per control, rows are exceptions
checks/os_checks.sh             EX-OS-01..02, one line per exception
config/example.env.example      settings template (no passwords)
config/approved_superusers.txt  roles allowed to be superuser or bypass RLS (EX-DB-01)
evidence/<timestamp>/           one folder per run, sealed with SHA256SUMS (created at run time)
```

## Controls

| ID | Control | Test |
| --- | --- | --- |
| EX-DB-01 | Only approved roles are superuser or bypass row-level security | `pg_roles` minus the approved list |
| EX-DB-02 | No `trust`, cleartext, `md5`, or `ident` rules in `pg_hba.conf`; no unparsed lines | `pg_hba_file_rules` |
| EX-DB-03 | Remote connections require TLS (`hostssl`, not `host`) | `pg_hba_file_rules`, excluding `reject` and loopback rules |
| EX-DB-04 | Passwords are stored with SCRAM | `password_encryption` |
| EX-DB-05 | TLS is enabled on the server | `ssl` |
| EX-DB-06 | Autovacuum is on | `autovacuum` |
| EX-DB-07 | No database is approaching transaction-ID wraparound | `age(datfrozenxid)` above 500 million |
| EX-DB-08 | No login role is past its expiry date | `rolvaliduntil` |
| EX-OS-01 | A non-empty backup newer than the limit exists | newest file in the backup directory |
| EX-OS-02 | `pg_hba.conf` and `postgresql.conf` are owned by `postgres` with mode 600 | `stat` |

## Setup

1. Create a read-only monitoring role. `pg_read_all_settings` lets it read settings
   such as `ssl` and `password_encryption`. Reading `pg_hba_file_rules` is limited to
   superusers by default, so grant that view and its function explicitly:

   ```sql
   CREATE ROLE example_monitor LOGIN;
   GRANT pg_read_all_settings TO example_monitor;
   GRANT SELECT ON pg_catalog.pg_hba_file_rules TO example_monitor;
   GRANT EXECUTE ON FUNCTION pg_catalog.pg_hba_file_rules() TO example_monitor;
   ```

2. Copy `config/example.env.example` to `config/example.env` and set the host,
   database, backup directory, and config directory. Do not put a password in
   this file. Use peer or certificate authentication, or a `PGPASSFILE` stored
   outside this folder.

3. Edit `config/approved_superusers.txt` to list the roles that may be superuser
   or bypass RLS.

4. Run it once by hand and read the output:

   ```bash
   ./run_checks.sh
   ```

5. Schedule it. Example cron entry:

   ```
   0 6 * * * /path/to/example-controls/run_checks.sh
   ```

## Reading the output

- `evidence/<timestamp>/all_exceptions.tsv` lists each exception as
  `CONTROL-ID<TAB>detail`.
- `run.txt` gives the summary. `db_errors.txt` and `os_errors.txt` show checks
  that failed to run.
- An exception means the control needs review. It is not an automatic failure.
  Record the decision and link the ticket next to the evidence.

## Design notes

- **Read-only.** Checks only read catalog views and config files.
- **Fail closed.** `ON_ERROR_STOP` makes a failing query count as an error, and
  an error fails the run. A check that can't run is not a pass.
- **Evidence is kept.** Each run gets its own folder, so no run overwrites
  another.
- **Sealed, not signed.** `SHA256SUMS` detects edits made after the run. Anyone
  who can rewrite the folder can rewrite the sums too, so keep a copy somewhere
  the runner can't write to.
- **Approved lists are reviewed changes.** `approved_superusers.txt` lives in
  version control, so every change leaves a record.

## Limits

- Automated checks show the state at the time they run. Controls such as access
  reviews and change approvals still need people and evidence.
- The exception list above is a starting point. Tune the thresholds and approved
  lists for your own environment.
