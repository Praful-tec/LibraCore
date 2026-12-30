# LibraCore – Digital Library Management System

## Project Overview

LibraCore is a Java 17 web application for a college library catalog, member accounts, book circulation, and overdue fines. It is a traditional Java web application for academic evaluation of Java, JDBC, Servlets, and JSP; it is packaged as a WAR for Apache Tomcat.

## Problem and Solution

Manual records make it difficult to find books, track copies and due dates, manage member access, and calculate overdue charges consistently. LibraCore centralizes these workflows and records them in MySQL.

```text
Browser → JSP / HTML / CSS / JavaScript → Jakarta Servlets → Services → DAOs → JDBC → MySQL
```

## Features

- Student registration, login, profile and password updates, borrowing history, and fine viewing.
- Librarian applications with administrator approval.
- Catalog search by title, author, ISBN, or category.
- Librarian book/category/member management, returns, and fine payment recording.
- Five-book borrowing limit, duplicate-loan prevention, 14-day due dates, and configurable late fines (default ₹2/day).
- Dashboards for catalog, circulation, members, applications, and fines.

## User Roles

| Role | Main capabilities |
|---|---|
| Student | Browse and search, borrow eligible books, view loans/history/fines, manage profile and password. |
| Librarian | Manage books, categories, and members; record returns; review circulation and fines. |
| Administrator | Use librarian workflows and approve or reject librarian applications. |

## Technology Stack and Architecture

- Java 17, Jakarta Servlet 6, JSP 3.1, JSTL 3, and Expression Language.
- MySQL 8 via JDBC and MySQL Connector/J; HikariCP connection pooling.
- Flyway versioned SQL migrations; SLF4J and Logback logging; BCrypt password hashing.
- Maven WAR packaging and Apache Tomcat 10.1+; HTML, CSS, and JavaScript frontend.
- JUnit 5 tests, including JSP compilation and MySQL 8 integration tests using Testcontainers.

### Servlet and JSP request flow

Servlet controllers extend `HttpServlet`, receive requests through `@WebServlet` mappings, call service interfaces, and forward view data to JSPs. Public entry pages are in `src/main/webapp/`; authenticated JSP views are under `WEB-INF/views/` so browsers cannot request them directly. JSPs use JSTL and Expression Language. Shared CSS and JavaScript are under `src/main/webapp/assets/`.

### JDBC, HikariCP, and concurrency

`DBConnection` lazily initializes a shared HikariCP connection pool from the `DB_*` environment variables. DAOs borrow connections from the pool and use JDBC prepared statements and try-with-resources to close statements, result sets, and connections. Pool size and timeout settings are configurable with `DB_POOL_*` variables and validated before startup; the web application context listener shuts down the pool when Tomcat stops.

Circulation operations use transactions, database row locks, and atomic inventory updates so concurrent borrow/return requests preserve loan and copy counts across application instances. A bounded `LibraryTaskExecutor` runs scheduled work: overdue-fine recalculation occurs daily, and Hikari pool metrics are logged periodically. Application startup fails if database initialization or migrations fail.

## Security

Passwords are stored as BCrypt hashes. Authentication and role-based authorization filters protect routes; session IDs rotate after login, sessions expire after 30 minutes, and logout invalidates the session. Authenticated POST requests use session-bound CSRF tokens. Responses include security headers, and session cookies use HttpOnly and SameSite=Lax, with Secure enabled in production.

Production configuration requires separate non-root application and migration accounts, restricted grants, and verified MySQL TLS. The production profile rejects disabled/unverified TLS and root application credentials. Keep credentials outside the repository and never use demo accounts for a public deployment.

### Logging and audit records

SLF4J with Logback writes operational events to the container console. `OperationalFilter` assigns a request ID and records request method, path, status, and duration without query strings. Pool metrics and startup, shutdown, request, and scheduled-task failures are logged. Health endpoints report liveness and readiness without exposing database details.

The `audit_logs` table records security and business events such as authentication, account/profile changes, circulation, fine payments, catalog changes, and librarian application decisions. Successful database changes and their audit records are written in the same transaction; an audit insert failure rolls the business change back. Audit records do not include passwords or session tokens.

## Database and Migrations

Flyway migrations in `src/main/resources/db/migration/` are applied at application startup before services are published:

- `V1` creates the initial schema.
- `V2` adds audit storage.
- `V3` adds catalog and circulation indexes.
- `V4` renames the audit table to `audit_logs`.

`database/schema.sql` mirrors V1 for review; Flyway is the authoritative installer. Migration history is stored in `flyway_schema_history`. For an existing database, back it up and compare its schema before deployment; Flyway baselines a non-empty untracked schema at V1 and applies later migrations. Do not reset a database containing data. `database/reset_database.sql` drops and recreates `library_management`.

The app account has catalog/circulation DML permissions. A separate migrator account has schema-change permissions. Local account templates are in `database/local_users.sql`; production grants are in `database/production_users.sql`. Replace all password placeholders before running either script. Optional demo records are in `database/sample_data.sql` and should be loaded only after migrations.

## Requirements

- JDK 17
- Maven 3.9+
- MySQL 8
- Apache Tomcat 10.1+
- Docker Engine for the Testcontainers MySQL integration tests

## Local Setup and Execution

Create the local database and restricted accounts. Replace the placeholders in the SQL template before executing it:

```bash
mysql -u root -p -e "CREATE DATABASE library_management CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
# After replacing the password placeholders in database/local_users.sql:
mysql -u root -p library_management < database/local_users.sql
```

Set the following environment variables in the process that starts Tomcat. Use local-only values; `sslMode=DISABLED` is suitable only for a trusted local development environment.

```text
DB_URL=jdbc:mysql://localhost:3306/library_management?serverTimezone=UTC&sslMode=DISABLED
DB_USERNAME=library_app
DB_PASSWORD=your-local-app-password
DB_MIGRATION_USERNAME=library_migrator
DB_MIGRATION_PASSWORD=your-local-migration-password
APP_ENV=development
```

Build the WAR and deploy it to Tomcat:

```bash
mvn clean package
```

Copy `target/campus-library.war` to Tomcat's `webapps/` directory and start Tomcat. Flyway applies migrations at startup. The default context path is `/campus-library`; browse to `http://localhost:8080/campus-library/`. To load optional demo records, run `database/sample_data.sql` after the application has migrated the schema.

After loading the sample data, these local-only demo accounts are available. The shared password is defined in `database/sample_data.sql`. Never use these credentials in production.

| Role | Email | Password |
|---|---|---|
| Student | `student@library.local` | `LibraryDemo9!` |
| Librarian | `librarian@library.local` | `LibraryDemo9!` |
| Administrator | `admin@library.local` | `LibraryDemo9!` |

Optional circulation settings are `LIBRARY_BORROW_DAYS` (default 14), `LIBRARY_BORROW_LIMIT` (default 5), and `LIBRARY_FINE_PER_DAY` (default 2.00). Connection pool settings can be configured with `DB_POOL_*` variables; defaults are validated at startup.

## Testing and Verification

Run the complete automated suite with Docker available:

```bash
mvn clean test
```

The verified local build ran `mvn --batch-mode clean package` and passed all 38 tests; GitHub Actions run #18 succeeded. To run the test suite without packaging, use `mvn clean test`. The automated suite includes application, security, schema/migration, JSP compilation, and MySQL Testcontainers integration coverage. To run only the MySQL integration class:

```bash
mvn -Dtest=MySqlCirculationIntegrationTest test
```

The integration tests use a disposable MySQL container and do not connect to the configured development database. Testcontainers requires Docker Engine to be running.

### JMeter Smoke Tests

Local JMeter smoke tests with 10 users reported:

| Scenario | Error rate | Throughput |
|---|---:|---:|
| Catalog search | 0% | Approximately 38 requests/second |
| Circulation borrow/return | 0% | Approximately 15 requests/second |

These 10-user results are smoke tests for the tested local setup, not 50-, 100-, or 500-user capacity benchmarks. They do not establish production capacity.

See [the local staging guide](performance/LOCAL-STAGING.md) for detailed setup and performance-test instructions.

## Screenshots

### Landing Page
![LibraCore Landing Page](screenshots/LibraCore-Library-Landing-Page.png)

### Browse Books
![LibraCore Browse Books](screenshots/LibraCore-Library-Browse-Book.png)

### Librarian Dashboard
![LibraCore Librarian Dashboard](screenshots/LibraCore-Librarian-Overview-Dashboard.png)

### Account Creation
![LibraCore Account Creation](screenshots/LibraCore-Library-Account-Create.png)
## Deployment Status

The repository includes an optional Oracle Cloud Compose example under `deployment/oracle/`. It documents a possible Tomcat, MySQL, and Caddy deployment configuration. Actual Oracle Cloud deployment or production hosting is not claimed as completed.
