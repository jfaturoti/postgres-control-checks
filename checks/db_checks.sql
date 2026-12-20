-- db_checks.sql
-- One SELECT per control. Each row returned is an exception that needs review.
-- No rows means the control passed for this run.
-- Run by run_checks.sh with -v approved='role1,role2' (comma-separated).

-- EX-DB-01: Only approved roles may be superuser or bypass row-level security.
SELECT 'EX-DB-01', rolname
FROM pg_roles
WHERE (rolsuper OR rolbypassrls)
  AND rolname <> ALL (string_to_array(:'approved', ','));

-- EX-DB-02: No trust, password (cleartext), md5, or ident rules in pg_hba.conf.
-- Lines that failed to parse are also exceptions.
SELECT 'EX-DB-02',
       line_number || ' ' || type || ' ' || coalesce(auth_method, '') || ' ' || coalesce(error, '')
FROM pg_hba_file_rules
WHERE auth_method IN ('trust', 'password', 'md5', 'ident')
   OR error IS NOT NULL;

-- EX-DB-03: Remote connections must use TLS ("hostssl"), not plain "host".
-- Reject rules are deny rules, not exposures, so they are excluded.
-- Loopback rules (127.0.0.1, ::1, samehost) never leave the machine, so they are excluded too.
SELECT 'EX-DB-03',
       line_number || ' ' || type || ' ' || coalesce(address, '')
FROM pg_hba_file_rules
WHERE type = 'host'
  AND auth_method <> 'reject'
  AND coalesce(address, '') NOT IN ('127.0.0.1', '::1', 'samehost');

-- EX-DB-04: Passwords are stored with SCRAM.
SELECT 'EX-DB-04', current_setting('password_encryption')
WHERE current_setting('password_encryption') <> 'scram-sha-256';

-- EX-DB-05: TLS is enabled on the server.
SELECT 'EX-DB-05', current_setting('ssl')
WHERE current_setting('ssl') <> 'on';

-- EX-DB-06: Autovacuum is on.
SELECT 'EX-DB-06', current_setting('autovacuum')
WHERE current_setting('autovacuum') <> 'on';

-- EX-DB-07: No database is approaching transaction-ID wraparound.
SELECT 'EX-DB-07', datname || ' ' || age(datfrozenxid)
FROM pg_database
WHERE datallowconn
  AND age(datfrozenxid) > 500000000;

-- EX-DB-08: No login role is past its expiry date.
SELECT 'EX-DB-08', rolname
FROM pg_roles
WHERE rolcanlogin
  AND rolvaliduntil IS NOT NULL
  AND rolvaliduntil < now();
