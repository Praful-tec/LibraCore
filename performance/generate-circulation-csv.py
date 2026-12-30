#!/usr/bin/env python3
"""Export private JMeter circulation fixtures from the dedicated staging database."""

import argparse
import csv
import os
import subprocess
from pathlib import Path

MAX_CIRCULATION_USERS = 500

parser = argparse.ArgumentParser()
parser.add_argument("output", type=Path, help="private CSV output path; do not commit")
parser.add_argument("--users", type=int, default=MAX_CIRCULATION_USERS,
                    help=f"fixture rows to export (1..{MAX_CIRCULATION_USERS})")
args = parser.parse_args()
if not 1 <= args.users <= MAX_CIRCULATION_USERS:
    parser.error(f"--users must be between 1 and {MAX_CIRCULATION_USERS}; the seed provides only {MAX_CIRCULATION_USERS} unique circulation fixtures")

mysql = os.environ.get("MYSQL_BIN", "mysql")
host = os.environ.get("MYSQL_HOST", "127.0.0.1")
port = os.environ.get("MYSQL_PORT", "3306")
user = os.environ.get("MYSQL_USER", "library_app_loadtest")
database = os.environ.get("MYSQL_DATABASE", "library_management_staging")
password = os.environ.get("MYSQL_PASSWORD")
if not password:
    raise SystemExit("Set MYSQL_PASSWORD in the environment; it is not read from command-line arguments.")
ssl_ca = os.environ.get("MYSQL_SSL_CA")
if not ssl_ca:
    raise SystemExit("Set MYSQL_SSL_CA to the trusted MySQL CA certificate; TLS certificate verification is required.")
ssl_ca_path = Path(ssl_ca)
if not ssl_ca_path.is_file() or ssl_ca_path.stat().st_size == 0 or not os.access(ssl_ca_path, os.R_OK):
    raise SystemExit(f"MYSQL_SSL_CA must name a readable, non-empty CA certificate: {ssl_ca_path}")

query = f"""
SELECT student.email, 'LibraryDemo9!', borrow_book.id, active_loan.id,
       'load-librarian@library.local', 'LibraryDemo9!'
FROM users student
JOIN books borrow_book ON borrow_book.isbn=CONCAT('LT', LPAD(1000 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(student.email, '@', 1), '-', -1) AS UNSIGNED), 11, '0'))
JOIN books loan_book ON loan_book.isbn=CONCAT('LT', LPAD(CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(student.email, '@', 1), '-', -1) AS UNSIGNED), 11, '0'))
JOIN (
    SELECT MIN(id) AS id, user_id, book_id
    FROM book_issues
    WHERE return_date IS NULL AND status IN ('ISSUED','OVERDUE')
    GROUP BY user_id, book_id
) active_loan ON active_loan.book_id=loan_book.id AND active_loan.user_id=student.id
JOIN users librarian ON librarian.email='load-librarian@library.local' AND librarian.role='LIBRARIAN' AND librarian.status='ACTIVE'
WHERE student.email LIKE 'load-student-%@library.local'
  AND student.role='STUDENT' AND student.status='ACTIVE'
  AND borrow_book.available_copies > 0
ORDER BY student.email
LIMIT {args.users}
"""
env = os.environ.copy()
env["MYSQL_PWD"] = password
process = subprocess.run(
    [mysql, "--host", host, "--port", port, "--user", user, "--database", database,
     "--ssl-mode=VERIFY_CA", "--ssl-ca", str(ssl_ca_path),
     "--batch", "--skip-column-names", "--raw", "--execute", query],
    env=env, check=True, capture_output=True, text=True,
)
rows = [line.split("\t") for line in process.stdout.splitlines() if line]
if len(rows) != args.users:
    raise SystemExit(f"Expected {args.users} complete circulation fixtures; found {len(rows)}. Run the appropriate isolated staging seed SQL first.")
if any(len(row) != 6 for row in rows):
    raise SystemExit("The staging query returned a malformed fixture row; no CSV was written.")
if (len({row[0] for row in rows}) != args.users
        or len({row[2] for row in rows}) != args.users
        or len({row[3] for row in rows}) != args.users):
    raise SystemExit("Fixtures must have unique students, borrowable book IDs, and active issue IDs; no CSV was written.")
if any(not row[0].startswith("load-student-") or not row[2].isdecimal() or not row[3].isdecimal()
       or row[4] != "load-librarian@library.local" for row in rows):
    raise SystemExit("The staging query returned an invalid student, book, issue, or librarian fixture; no CSV was written.")
args.output.parent.mkdir(parents=True, exist_ok=True)
with args.output.open("w", newline="", encoding="utf-8") as output:
    writer = csv.writer(output)
    writer.writerow(["studentEmail", "studentPassword", "bookId", "issueId", "librarianEmail", "librarianPassword"])
    writer.writerows(rows)
try:
    args.output.chmod(0o600)
except OSError:
    pass
print(f"Wrote {len(rows)} private circulation rows to {args.output}")
