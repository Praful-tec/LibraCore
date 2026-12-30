#!/bin/sh
set -eu

: "${MYSQL_TLS_CA_FILE:=/run/mysql-tls/ca.pem}"
: "${MYSQL_TRUSTSTORE_PASSWORD:?MYSQL_TRUSTSTORE_PASSWORD is required}"

if [ ! -s "$MYSQL_TLS_CA_FILE" ]; then
  echo "Local staging startup failed: MySQL CA certificate is missing or empty at $MYSQL_TLS_CA_FILE." >&2
  exit 1
fi
if ! rm -f /tmp/campus-library-local-mysql-truststore.p12; then
  echo 'Local staging startup failed: could not reset the temporary MySQL CA truststore.' >&2
  exit 1
fi
if ! keytool -importcert -noprompt -trustcacerts -alias campus-library-local-mysql-ca \
  -file "$MYSQL_TLS_CA_FILE" \
  -keystore /tmp/campus-library-local-mysql-truststore.p12 \
  -storetype PKCS12 -storepass "$MYSQL_TRUSTSTORE_PASSWORD"; then
  echo 'Local staging startup failed: could not initialize the MySQL CA truststore.' >&2
  exit 1
fi
if [ ! -s /tmp/campus-library-local-mysql-truststore.p12 ]; then
  echo 'Local staging startup failed: MySQL CA truststore is missing or empty after import.' >&2
  exit 1
fi

exec "$@"
