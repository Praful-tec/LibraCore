#!/usr/bin/env python3
"""Render the staging database-user SQL to a private path without printing secrets."""

import argparse
import os
import re
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("output", type=Path, help="private SQL output path outside the repository")
args = parser.parse_args()

repository = Path(__file__).resolve().parents[1]
output = args.output.resolve()
if output == repository or repository in output.parents:
    parser.error("output must be outside the repository so database secrets cannot be committed")

secrets = {
    "REPLACE_WITH_64_HEX_APP_SECRET": os.environ.get("DB_APP_PASSWORD", ""),
    "REPLACE_WITH_64_HEX_MIGRATOR_SECRET": os.environ.get("DB_MIGRATOR_PASSWORD", ""),
}
root_password = os.environ.get("MYSQL_ROOT_PASSWORD", "")
for name, secret in secrets.items():
    if not re.fullmatch(r"[0-9a-fA-F]{64}", secret):
        raise SystemExit(f"The secret for {name} must be a separate 64-character hexadecimal password in the environment.")
if not re.fullmatch(r"[0-9a-fA-F]{64}", root_password):
    raise SystemExit("MYSQL_ROOT_PASSWORD must be a separate 64-character hexadecimal password in the environment.")
if len({root_password.lower(), *(secret.lower() for secret in secrets.values())}) != 3:
    raise SystemExit("MYSQL_ROOT_PASSWORD, DB_APP_PASSWORD, and DB_MIGRATOR_PASSWORD must all be different.")

template = Path(__file__).with_name("create-loadtest-users.sql").read_text(encoding="utf-8")
rendered = template
for placeholder, secret in secrets.items():
    rendered = rendered.replace(placeholder, secret)
if any(placeholder in rendered for placeholder in secrets):
    raise SystemExit("The staging SQL template still contains an unresolved password placeholder.")

output.parent.mkdir(parents=True, exist_ok=True)
with output.open("w", encoding="utf-8", newline="\n") as private_sql:
    private_sql.write(rendered)
try:
    output.chmod(0o600)
except OSError:
    pass
print(f"Wrote private staging-user SQL to {output}")
