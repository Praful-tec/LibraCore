#!/bin/bash
set -euo pipefail

source_ca=/var/lib/mysql/ca.pem
exported_ca=/run/mysql-tls/ca.pem

if [[ ! -s "$source_ca" ]]; then
  echo "Staging MySQL TLS export failed: $source_ca is missing or empty." >&2
  exit 1
fi
if ! cp "$source_ca" "$exported_ca"; then
  echo "Staging MySQL TLS export failed: could not copy CA to $exported_ca." >&2
  exit 1
fi
if ! chmod 0644 "$exported_ca"; then
  echo "Staging MySQL TLS export failed: could not set $exported_ca permissions to 0644." >&2
  exit 1
fi
if [[ ! -s "$exported_ca" ]]; then
  echo "Staging MySQL TLS export failed: $exported_ca is missing or empty after copying." >&2
  exit 1
fi
