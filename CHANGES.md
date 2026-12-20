# Changes in this revision

- Fixed the setup grants. `pg_read_all_settings` alone cannot read `pg_hba_file_rules`, so EX-DB-02
  and EX-DB-03 failed on a fresh install (the runner correctly reported this as an error rather
  than a pass). Setup now grants SELECT on the view and EXECUTE on its function.
- EX-DB-03 no longer flags loopback rules (`127.0.0.1`, `::1`, `samehost`). Those connections never
  leave the machine, so they raised exceptions that needed no action.

Tested against PostgreSQL 16 with planted violations: an unapproved superuser, an expired login,
`trust` rules, a non-TLS remote rule and TLS turned off were all reported, loopback rules were not,
and the evidence checksums verified.
