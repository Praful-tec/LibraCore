# Local JMeter staging environment

This setup is separate from `deployment/oracle/compose.yaml`. It uses its own Compose project, an internal network for MySQL and Tomcat, separate MySQL data/TLS volumes, and a small port-publisher service on a second bridge network. The database and app have no outbound network access. Only the port-publisher joins the second network, and it publishes HTTP and TLS-passthrough MySQL ports on `127.0.0.1` only. Never point this environment at production. The example starts with 100 synthetic books, 10 students, one librarian, 10 overdue loans, and 10 distinct borrow targets.

The local app remains in `APP_ENV=development` so JMeter can use HTTP on loopback. MySQL still requires TLS. Both the Java app and the CSV generator verify the MySQL CA. The staging runtime and migration accounts are separate and restricted to the staging schema.

## Prepare private staging secrets

Run these PowerShell commands from the repository root. The secrets, rendered SQL, CA certificate, CSV, and result reports stay in `%LOCALAPPDATA%\CampusLibraryJMeter`, outside the Git working tree.

```powershell
$StageDir = Join-Path $env:LOCALAPPDATA 'CampusLibraryJMeter'
New-Item -ItemType Directory -Force -Path $StageDir | Out-Null

function New-HexSecret {
    $bytes = New-Object byte[] 32
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
    return -join ($bytes | ForEach-Object { $_.ToString('x2') })
}

$env:MYSQL_ROOT_PASSWORD = New-HexSecret
$env:DB_APP_PASSWORD = New-HexSecret
$env:DB_MIGRATOR_PASSWORD = New-HexSecret
$env:MYSQL_TRUSTSTORE_PASSWORD = New-HexSecret

@"
MYSQL_ROOT_PASSWORD=$($env:MYSQL_ROOT_PASSWORD)
DB_APP_PASSWORD=$($env:DB_APP_PASSWORD)
DB_MIGRATOR_PASSWORD=$($env:DB_MIGRATOR_PASSWORD)
MYSQL_TRUSTSTORE_PASSWORD=$($env:MYSQL_TRUSTSTORE_PASSWORD)
"@ | Set-Content -LiteralPath (Join-Path $StageDir 'staging.env') -Encoding ascii

py -3 performance/render-loadtest-users.py (Join-Path $StageDir 'create-loadtest-users.sql')
$Compose = @('-p', 'campus-library-jmeter', '-f', 'performance/compose.local.yaml', '--env-file', (Join-Path $StageDir 'staging.env'))
```

Keep this PowerShell session open so the renderer and CSV generator inherit the secrets. The renderer refuses output paths inside the repository. The private directory inherits the current Windows user's local profile ACL; keep it private.

## Start MySQL, create accounts, and migrate

First package the app, then start only the local database. Its TLS-volume preparation service grants write access to the MySQL UID only; the exported CA is readable but not writable by other container users. MySQL's healthcheck waits for both the CA export and database availability.

```powershell
mvn --batch-mode clean package
docker compose @Compose up -d database
```

The database image creates the empty `library_management_staging` schema. Rendered account SQL uses distinct random passwords and creates `library_app_loadtest` with CRUD grants and `library_migrator_loadtest` with Flyway schema-migration grants. Copy it into the database container and apply it as root. This is a DBA-only step; do not use the root account for the application.

```powershell
$UsersSql = Join-Path $StageDir 'create-loadtest-users.sql'
docker compose @Compose cp $UsersSql database:/tmp/create-loadtest-users.sql
docker compose @Compose exec -T database sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql --protocol=socket -uroot < /tmp/create-loadtest-users.sql'
docker compose @Compose exec -T database rm -f /tmp/create-loadtest-users.sql
```

Start Tomcat after account creation. Flyway applies V1–V4 to the fresh schema using the migration account; the application pool then uses the runtime account. The local entrypoint imports only `/var/lib/mysql/ca.pem` exported into the shared TLS volume into an ephemeral PKCS12 truststore. The API mounts the CA volume read-only, and its JDBC URL uses `sslMode=VERIFY_CA`.

```powershell
docker compose @Compose up -d application port-publisher
Invoke-WebRequest -UseBasicParsing 'http://127.0.0.1:8081/campus-library/health/ready'
```

The port-publisher joins both the internal `loadtest` network and a normal bridge network. It alone publishes `127.0.0.1:8081` for HTTP and `127.0.0.1:3307` for MySQL. HAProxy forwards HTTP to Tomcat and considers the application backend healthy only when `GET /campus-library/health/ready` returns HTTP 200. It forwards MySQL in TCP mode, preserving the TLS connection end-to-end without terminating it. If Tomcat is still starting, HAProxy remains available and marks the application backend healthy after the readiness check succeeds.

The local Tomcat service uses the same `tomcat:10.1-jdk17-temurin` image as [Dockerfile](../Dockerfile), but mounts the WAR at `webapps/campus-library.war`. This deliberately gives it the `/campus-library` context used by the JMeter plans; the production Dockerfile installs `ROOT.war` instead.

## Seed and export 10 circulation rows

Run the new seed only in this isolated container, after Flyway has created the tables. It is for the first 10-user smoke run. It is idempotent for initial inserts, but circulation changes inventory and loan state; recreate this project's volumes before repeating the circulation test.

```powershell
$SeedSql = (Resolve-Path performance/seed-small-dataset.sql).Path
docker compose @Compose cp $SeedSql database:/tmp/seed-small-dataset.sql
docker compose @Compose exec -T database sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql --protocol=socket -uroot < /tmp/seed-small-dataset.sql'
docker compose @Compose exec -T database rm -f /tmp/seed-small-dataset.sql

$DbContainer = (docker compose @Compose ps -q database).Trim()
$CaPath = Join-Path $StageDir 'mysql-ca.pem'
docker cp "${DbContainer}:/run/mysql-tls/ca.pem" $CaPath
```

The seed creates the ISBN ranges expected by the generator: each `load-student-NNNNN` has one active overdue loan for `LT...NNNNN` and one available borrow target for `LT...(1000+NNNNN)`. The bcrypt hash was checked against the app's `PasswordUtil.matches`: `LibraryDemo9!` matches. It is a known demo-only password and must never be reused outside this isolated test environment.

The CSV generator now requires `MYSQL_SSL_CA` and passes `--ssl-mode=VERIFY_CA` to the MySQL CLI. Install a MySQL 8 client on Windows and set its path if `mysql.exe` is not already on `PATH`.

```powershell
$env:MYSQL_HOST = '127.0.0.1'
$env:MYSQL_PORT = '3307'
$env:MYSQL_USER = 'library_app_loadtest'
$env:MYSQL_DATABASE = 'library_management_staging'
$env:MYSQL_PASSWORD = $env:DB_APP_PASSWORD
$env:MYSQL_SSL_CA = $CaPath
# Optional if mysql.exe is not on PATH:
# $env:MYSQL_BIN = 'C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe'
$CsvPath = Join-Path $StageDir 'circulation-10.csv'
py -3 performance/generate-circulation-csv.py $CsvPath --users 10
```

The CSV contains demo passwords, so keep it in the private directory. The generator checks row count and uniqueness before writing it.

## Run the initial 10-user tests

Run JMeter in non-GUI mode, from the repository root, and keep JTL/HTML reports outside Git. Search is read-only; run it before circulation. The plans share a CSV reader across threads, do not recycle rows, and stop threads on CSV exhaustion. Pass the same explicit CSV path to both plans: search plans default to `performance/circulation-users.csv`, while circulation defaults to `performance/users.csv`.

```powershell
$JMeter = 'C:\apache-jmeter-5.6.3\bin\jmeter.bat'
$CsvJMeterPath = $CsvPath.Replace('\', '/')
$Results = Join-Path $StageDir 'results'
New-Item -ItemType Directory -Force -Path $Results | Out-Null

& $JMeter -n -t performance/catalog-search-50-users.jmx -JUSERS=10 -JHOLD_SECONDS=60 `
  -JUSERS_CSV=$CsvJMeterPath -Jhost=127.0.0.1 -Jport=8081 -Jprotocol=http -Jcontext=/campus-library `
  -l (Join-Path $Results 'search-10.jtl') -e -o (Join-Path $Results 'search-10-report')

& $JMeter -n -t performance/circulation-borrow-return.jmx -JUSERS=10 -JRAMP_SECONDS=10 `
  -JUSERS_CSV=$CsvJMeterPath -Jhost=127.0.0.1 -Jport=8081 -Jprotocol=http -Jcontext=/campus-library `
  -l (Join-Path $Results 'circulation-10.jtl') -e -o (Join-Path $Results 'circulation-10-report')
```

Do not treat performance as measured until the runs complete successfully. Record the machine limits, dataset size, duration/ramp, p95 latency, throughput, errors, and Hikari active/idle/waiting values from actual results. A 10-user run on this constrained Docker Desktop is only a setup/smoke check; do not infer 50/100/500-user capacity from it.

## Tear down

The explicit project name confines cleanup to this staging setup. `-v` removes its separate data and TLS volumes; never omit the project and compose file when cleaning up.

```powershell
docker compose @Compose down -v
```

Delete the private staging directory when finished. Never connect these commands to `deployment/oracle/compose.yaml` or a production database.
