# Development and tests

Run commands from the repository root. The standard unit suite uses SQLite
in-memory databases and isolated logic:

```sh
gleam test
```

The E2E suite covers SQLite file databases and MySQL. Start the Compose MySQL
service, then set `MYSQL_URL` to the test database:

```sh
docker compose up -d mysql
GDO_TEST_SUITE=e2e MYSQL_URL=mysql://gdo:dev@127.0.0.1:3306/gdo gleam test
```

For TLS coverage, the fixture script requires OpenSSL. Compose starts a TLS
MySQL server on host port `13307` and a plaintext server on `13308`:

```sh
./scripts/prepare_mysql_tls_certs.sh
docker compose up -d --wait mysql-tls mysql-plain
GDO_TEST_SUITE=e2e \
  MYSQL_URL=mysql://gdo:dev@127.0.0.1:13308/gdo_test \
  MYSQL_TLS_URL=mysql://gdo:dev@localhost:13307/gdo_test \
  MYSQL_PLAIN_URL=mysql://gdo:dev@127.0.0.1:13308/gdo_test \
  MYSQL_TLS_CA_FILE="$PWD/test/e2e/mysql-tls/ca.pem" \
  MYSQL_TLS_INVALID_CA_FILE="$PWD/test/e2e/mysql-tls/invalid-ca.pem" \
  gleam test
```

`MYSQL_URL` uses the same URL format as the application. URL-encode credentials
that contain reserved characters. SQLite E2E uses temporary files and requires
no server. The GitHub Actions workflow runs unit and E2E suites separately.

Check formatting with:

```sh
gleam format --check src test
```

## Local Compose services

`compose.yaml` defines MySQL, plus TLS-enabled and plaintext MySQL fixtures for
E2E tests. Start just the regular MySQL service with `docker compose up -d
mysql`; `docker compose down` stops the Compose services. Compose service
credentials and ports are configured in `compose.yaml`; use environment
variables there to override values when needed. No PostgreSQL or MariaDB
service is currently defined in this repository's Compose file.
