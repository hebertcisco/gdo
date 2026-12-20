# gdo

[![test](https://github.com/hebertcisco/gdo/actions/workflows/test.yml/badge.svg)](https://github.com/hebertcisco/gdo/actions/workflows/test.yml)

`gdo` is a typed database access library for Gleam.

It provides a small, functional API for:

- opening SQLite and MySQL connections
- executing prepared statements
- reading rows through typed decoders
- running explicit transactions
- handling failures through structured errors

## Features

- idiomatic Gleam API
- `Result`-based error handling
- SQLite and MySQL drivers
- positional and named parameters
- prepared statement workflow
- explicit transaction control
- typed row decoding helpers
- structured connection, query, transaction, and decode errors

## Installation

```sh
gleam add gdo
```

## Quick Start

```gleam
import gdo
import gdo/connection
import gdo/decode
import gdo/error.{type Error}
import gdo/result
import gdo/value.{Int, Positional, String}
import gleam/option.{None, Some}

pub fn main() -> Result(Nil, Error) {
  use db <- result.try(gdo.open_sqlite("file:app.sqlite"))

  use _ <- result.try(
    connection.exec(
      db,
      "create table if not exists users (id integer primary key, name text not null)",
      [],
    ),
  )

  use insert_result <- result.try(
    connection.exec(db, "insert into users (id, name) values (?, ?)", [
      Positional(Int(1)),
      Positional(String("Ana")),
    ]),
  )

  let last_id = result.last_insert_id(insert_result)
  let _ = last_id

  use maybe_row <- result.try(
    connection.query_one(db, "select id, name from users where id = ?", [
      Positional(Int(1)),
    ]),
  )

  case maybe_row {
    Some(current_row) -> {
      let decoder =
        decode.map2(
          decode.column_at(0, using: decode.int()),
          decode.column_at(1, using: decode.string()),
          with: fn(id, name) { #(id, name) },
        )

      let assert Ok(#(id, name)) = decode.decode(current_row, using: decoder)
      let _ = #(id, name)
      connection.close(db)
    }

    None -> connection.close(db)
  }
}
```

## Connection Workflow

Use `gdo.open_sqlite` for embedded SQLite databases, or `gdo.open_mysql` for
network MySQL connections. When you want to build the configuration explicitly,
use `connection.open` with a driver-specific config helper.

```gleam
import gdo
import gdo/connection

pub fn open_database() {
  let assert Ok(db) =
    gdo.sqlite_config("file:app.sqlite")
    |> connection.open

  assert connection.in_transaction(db) == False
}
```

MySQL configuration follows the same shape, while using the shared server
connection primitives under the hood:

```gleam
import gdo
import gdo/connection

pub fn open_mysql_database() {
  let assert Ok(db) =
    gdo.mysql_config("127.0.0.1", 3306, "app", "root", "secret")
    |> connection.with_option("connect_timeout", "2000")
    |> connection.open

  assert connection.in_transaction(db) == False
}
```

For one-shot calls there are root helpers for both drivers:

- `gdo.exec_sqlite`
- `gdo.query_one_sqlite`
- `gdo.query_all_sqlite`
- `gdo.exec_mysql`
- `gdo.query_one_mysql`
- `gdo.query_all_mysql`

These helpers open a connection for the operation and return the typed result
directly.

## Statement Workflow

Prepare statements when you want to reuse SQL, validate placeholder style once,
or keep execution and reading separate.

```gleam
import gdo
import gdo/connection
import gdo/statement
import gdo/value.{Named, String}

pub fn find_user_by_email() {
  let assert Ok(db) = gdo.open_sqlite("file:app.sqlite")
  let assert Ok(stmt) =
    connection.prepare(db, "select id, email from users where email = :email")

  let assert Ok(Some(current_row)) =
    statement.query_one(stmt, [Named("email", String("ana@example.com"))])

  let _ = current_row
}
```

`gdo` supports:

- positional placeholders: `?`
- named placeholders: `:name`

Mixing placeholder styles in the same statement is rejected during preparation.

## Transaction Workflow

Transactions are explicit and keep the connection immutable from the caller's
point of view.

```gleam
import gdo
import gdo/connection
import gdo/value.{Int, Positional, String}

pub fn create_user() {
  let assert Ok(db) = gdo.open_sqlite("file:app.sqlite")
  let assert Ok(db) = connection.begin(db)

  let assert Ok(_) =
    connection.exec(db, "insert into users (id, name) values (?, ?)", [
      Positional(Int(1)),
      Positional(String("Ana")),
    ])

  let assert Ok(db) = connection.commit(db)
  let _ = db
}
```

Use `connection.rollback` when the unit of work should be discarded.

## Row Decoding

Rows can be inspected directly with `row.get` and `row.get_at`, or decoded into
application values with `gdo/decode`.

```gleam
import gdo/decode

pub fn user_decoder() {
  decode.map2(
    decode.column_at(0, using: decode.int()),
    decode.column_at(1, using: decode.string()),
    with: fn(id, name) { User(id:, name:) },
  )
}

pub type User {
  User(id: Int, name: String)
}
```

Available decoders include:

- `decode.int`
- `decode.float`
- `decode.bool`
- `decode.string`
- `decode.bytes`
- `decode.nullable`
- `decode.map`
- `decode.map2`
- `decode.map3`

## Error Model

`gdo` keeps failures inside the public `Error` type:

- `ConnectionError`
- `QueryError`
- `TransactionError`
- `DecodeError`
- `UnsupportedFeature`
- `InvalidConfiguration`

Helpers in `gdo/error` expose the common fields:

- `error.message`
- `error.code`
- `error.sqlstate`

Typical handling looks like this:

```gleam
import gdo
import gdo/error

pub fn run_query() {
  case gdo.open_sqlite("file:app.sqlite") {
    Ok(_) -> Nil
    Error(err) -> {
      let _message = error.message(err)
      let _code = error.code(err)
      let _sqlstate = error.sqlstate(err)
      Nil
    }
  }
}
```

## SQLite Notes

Current SQLite support includes:

- real connection open and close
- prepared statement execution
- reads through `query_one` and `query_all`
- transaction operations
- `last_insert_id`
- driver error mapping into `gdo/error`

Current SQLite limitation:

- the JavaScript SQLite path is currently Deno-specific through `sqlight`
- result rows are most reliable through positional access and
  `decode.column_at`. The current SQLite path does not yet expose real column
  names from backend metadata, so rows returned from queries use synthetic
  column names internally.

## MySQL Notes

Current MySQL support includes:

- network connection lifecycle
- prepared execution through the shared statement API
- reads through `query_one` and `query_all`
- transaction operations
- `last_insert_id`
- driver error mapping with MySQL code and SQLSTATE when available

Current MySQL limitations:

- the first MySQL runtime path is Erlang-only
- the JavaScript target returns an explicit unsupported-driver error for MySQL
- named placeholders are rewritten to positional execution before reaching the
  MySQL client runtime
- multiple result sets are not exposed through the current `gdo` query API

## Contributing

Contributions are welcome. Read [CONTRIBUTING.md](./CONTRIBUTING.md),
[CODE_OF_CONDUCT.md](./CODE_OF_CONDUCT.md), and [SECURITY.md](./SECURITY.md)
before opening a pull request.

## License

This project is licensed under the Apache License 2.0. See [LICENSE](./LICENSE).

## Development

From the `gdo` directory:

```sh
# Unit tests (SQLite in-memory and isolated logic)
gleam test

# E2E tests (SQLite file databases and MySQL from MYSQL_URL)
docker compose up -d mysql
GDO_TEST_SUITE=e2e MYSQL_URL=mysql://gdo:dev@127.0.0.1:3306/gdo gleam test

# TLS E2E fixtures (requires OpenSSL and Docker Compose)
./scripts/prepare_mysql_tls_certs.sh
docker compose up -d --wait mysql-tls mysql-plain
GDO_TEST_SUITE=e2e \
  MYSQL_URL=mysql://gdo:dev@127.0.0.1:13308/gdo_test \
  MYSQL_TLS_URL=mysql://gdo:dev@localhost:13307/gdo_test \
  MYSQL_PLAIN_URL=mysql://gdo:dev@127.0.0.1:13308/gdo_test \
  MYSQL_TLS_CA_FILE="$PWD/test/e2e/mysql-tls/ca.pem" \
  MYSQL_TLS_INVALID_CA_FILE="$PWD/test/e2e/mysql-tls/invalid-ca.pem" \
  gleam test

gleam format --check src test
```

The E2E suite uses the same `MYSQL_URL` format as the application, including
URL-encoded credentials when they contain reserved characters. The GitHub
Actions workflow starts a MySQL service and runs both suites separately;
SQLite E2E coverage uses temporary file databases and needs no separate server.
MySQL `require_tls` and `prefer_tls` both verify the trusted certificate chain
and hostname. Erlang's MySQL client cannot safely authenticate a plaintext
downgrade, so `prefer_tls` also fails when the server does not support TLS; it
does not retry without encryption.

### Local databases

The repository includes a Docker Compose setup for MySQL, PostgreSQL, and
MariaDB. Start all three services from the `gdo` directory with:

```sh
docker compose up -d
```

The default connection settings are:

| Service | Host | Port | Database | User | Password |
| --- | --- | ---: | --- | --- | --- |
| MySQL | `127.0.0.1` | `3306` | `gdo` | `gdo` | `dev` |
| PostgreSQL | `127.0.0.1` | `5432` | `gdo` | `gdo` | `dev` |
| MariaDB | `127.0.0.1` | `3307` | `gdo` | `gdo` | `dev` |

MySQL and MariaDB both use container port `3306`, so MariaDB is published on
host port `3307` by default. Each service stores data in its own named Docker
volume. Stop the services with `docker compose down`; to also remove their
stored data, run `docker compose down --volumes`.

You can override the defaults with environment variables when starting Compose.
For example:

```sh
MYSQL_PASSWORD=my-mysql-password \
POSTGRES_PASSWORD=my-postgres-password \
MARIADB_PASSWORD=my-mariadb-password \
docker compose up -d
```

Available variables are `MYSQL_ROOT_PASSWORD`, `MYSQL_DATABASE`, `MYSQL_USER`,
`MYSQL_PASSWORD`, `MYSQL_PORT`, `POSTGRES_DB`, `POSTGRES_USER`,
`POSTGRES_PASSWORD`, `POSTGRES_PORT`, `MARIADB_ROOT_PASSWORD`,
`MARIADB_DATABASE`, `MARIADB_USER`, `MARIADB_PASSWORD`, and `MARIADB_PORT`.
The default development passwords are intentionally simple; set your own
values for environments that need stronger credentials.
