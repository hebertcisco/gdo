# Connections and queries

`gdo` exposes SQLite and MySQL through `gdo/connection`. A connection is an
explicit resource: close it after the work that uses it, including when a query
fails. `connection.close` returns `Result(Nil, Error)`.

## Explicit connections

Use `open_sqlite` or `open_mysql` when multiple statements need the same
connection or when the work uses a transaction. Always handle each returned
connection value from transaction operations (`begin`, `commit`, and
`rollback`):

```gleam
import gdo
import gdo/connection
import gdo/value.{Int, Positional}

pub fn add_record() {
  let assert Ok(db) = gdo.open_sqlite("file:app.sqlite")
  let assert Ok(db) = connection.begin(db)
  let assert Ok(_) =
    connection.exec(db, "insert into records (id) values (?)", [
      Positional(Int(1)),
    ])
  let assert Ok(db) = connection.commit(db)
  connection.close(db)
}
```

For error-aware code, use `Result` control flow and ensure the cleanup path runs
whether the operation succeeds or fails. Do not discard a connection before
closing it.

## One-shot helpers

The root module has `exec_*`, `query_one_*`, and `query_all_*` helpers for
SQLite and MySQL. Each opens a connection for one operation. SQLite helpers
close the connection before returning and preserve an operation error if
cleanup also fails. Use explicit connections for transactions, repeated
queries, or any workflow that must share connection state.

The `_as` SQLite helpers (`query_one_sqlite_as` and `query_all_sqlite_as`) also
open and close their own connection and decode returned rows with a
`gdo/decode` decoder.

## Parameters and rows

Use `Positional(value)` with `?` placeholders or `Named(name, value)` with
`:name` placeholders. Do not mix placeholder styles in one statement. Rows can
be read with `gdo/row` accessors or converted to application types with
`gdo/decode`. Positional decoder access through `decode.column_at` is the most
portable choice; SQLite currently uses synthetic internal names rather than
backend-provided column names.

## MySQL TLS

Build a MySQL config with `connection.server`, passing
`connection.username_and_password` and one of `connection.disable_tls`,
`connection.prefer_tls`, or `connection.require_tls`. `require_tls` and
`prefer_tls` validate the trusted certificate chain and hostname. The current
Erlang client cannot safely authenticate a plaintext downgrade, so
`prefer_tls` also fails if the server does not support TLS; it does not retry
without encryption. JavaScript MySQL is currently unsupported.
