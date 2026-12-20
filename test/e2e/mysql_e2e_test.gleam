import envoy
import gdo/connection
import gdo/driver
import gdo/error
import gdo/result
import gdo/row
import gdo/value.{Int, Named, Positional, String}
import gleam/option.{None, Some}
import gleam/string
import support/mysql
import support/suite

type MysqlEndpoint {
  MysqlEndpoint(
    host: String,
    port: Int,
    database: String,
    authentication: driver.Authentication,
  )
}

fn endpoint(config: connection.ConnectionConfig) -> MysqlEndpoint {
  let assert driver.ServerDatabase(driver.NetworkEndpoint(
    host:,
    port:,
    database:,
    authentication:,
    ..,
  )) = connection.config_target(config)
  MysqlEndpoint(host:, port:, database:, authentication:)
}

fn config_with_tls(
  endpoint: MysqlEndpoint,
  tls: driver.TransportSecurity,
  ca_file: String,
) -> connection.ConnectionConfig {
  let MysqlEndpoint(host:, port:, database:, authentication:) = endpoint
  connection.server(driver.MySql, host, port, database, authentication, tls)
  |> connection.with_option("ssl_cacertfile", ca_file)
}

fn config_with_host(
  endpoint: MysqlEndpoint,
  host: String,
) -> connection.ConnectionConfig {
  let MysqlEndpoint(port:, database:, authentication:, ..) = endpoint
  connection.server(
    driver.MySql,
    host,
    port,
    database,
    authentication,
    connection.require_tls(),
  )
}

fn assert_connection_succeeds(config: connection.ConnectionConfig) {
  let assert Ok(conn) = connection.open(config)
  let assert Ok(_) = connection.close(conn)
  Nil
}

pub fn mysql_tls_modes_require_verified_tls_integration_test() {
  case suite.is_e2e() {
    False -> Nil
    True -> {
      let assert Ok(tls_url) = envoy.get("MYSQL_TLS_URL")
      let assert Ok(plain_url) = envoy.get("MYSQL_PLAIN_URL")
      let assert Ok(ca_file) = envoy.get("MYSQL_TLS_CA_FILE")
      let assert Ok(invalid_ca_file) = envoy.get("MYSQL_TLS_INVALID_CA_FILE")
      let assert Ok(tls_config) = mysql.config_from_url(tls_url)
      let assert Ok(plain_config) = mysql.config_from_url(plain_url)
      let tls_endpoint = endpoint(tls_config)
      let plain_endpoint = endpoint(plain_config)

      assert_connection_succeeds(config_with_tls(
        tls_endpoint,
        connection.require_tls(),
        ca_file,
      ))

      // The TLS fixture's certificate is valid only for localhost.
      let invalid_hostname =
        config_with_host(tls_endpoint, "127.0.0.1")
        |> connection.with_option("ssl_cacertfile", ca_file)
      let assert Error(_) = connection.open(invalid_hostname)
      assert_connection_succeeds(config_with_tls(
        tls_endpoint,
        connection.prefer_tls(),
        ca_file,
      ))

      let MysqlEndpoint(host:, port:, database:, authentication:) =
        plain_endpoint
      let require_plain =
        connection.server(
          driver.MySql,
          host,
          port,
          database,
          authentication,
          connection.require_tls(),
        )
      let prefer_plain =
        connection.server(
          driver.MySql,
          host,
          port,
          database,
          authentication,
          connection.prefer_tls(),
        )
      let assert Error(error.ConnectionError(message:, ..)) =
        connection.open(require_plain)
      assert string.contains(string.lowercase(message), "ssl")
      // mysql's Erlang client cannot safely downgrade after negotiation. prefer_tls
      // therefore also fails against a plaintext-only server; it never retries plaintext.
      let assert Error(error.ConnectionError(message:, ..)) =
        connection.open(prefer_plain)
      assert string.contains(string.lowercase(message), "ssl")

      let MysqlEndpoint(host:, port:, database:, authentication:) = tls_endpoint
      let bad_ca =
        connection.server(
          driver.MySql,
          host,
          port,
          database,
          authentication,
          connection.require_tls(),
        )
        |> connection.with_option("ssl_cacertfile", "/tmp/gdo-missing-ca.pem")
      let assert Error(_) = connection.open(bad_ca)

      let invalid_ca =
        connection.server(
          driver.MySql,
          host,
          port,
          database,
          authentication,
          connection.require_tls(),
        )
        |> connection.with_option("ssl_cacertfile", invalid_ca_file)
      let assert Error(error.ConnectionError(..)) = connection.open(invalid_ca)
      Nil
    }
  }
}

pub fn mysql_roundtrip_integration_test() {
  case suite.is_e2e() {
    False -> Nil
    True -> {
      let assert Ok(Some(config)) = mysql.config_from_environment()

      let assert Ok(conn) = connection.open(config)
      let assert Ok(_) =
        connection.exec(conn, "drop table if exists gdo_issue18_users", [])
      let assert Ok(_) =
        connection.exec(
          conn,
          "create table gdo_issue18_users (id integer primary key auto_increment, email varchar(255) not null unique, active integer not null)",
          [],
        )
      let assert Ok(exec_result) =
        connection.exec(
          conn,
          "insert into gdo_issue18_users (email, active) values (:email, :active)",
          [Named("email", String("ana@example.com")), Named("active", Int(1))],
        )
      let assert Some(last_insert_id) = result.last_insert_id(exec_result)
      let assert Ok(Some(current_row)) =
        connection.query_one(
          conn,
          "select id, email, active from gdo_issue18_users where email = :email or email = :email",
          [Named("email", String("ana@example.com"))],
        )

      assert result.rows_affected(exec_result) == 1
      assert connection.last_insert_id(conn) == Some(last_insert_id)
      assert row.get(current_row, "email") == Ok(String("ana@example.com"))
      assert row.get(current_row, "active") == Ok(Int(1))
      assert connection.close(conn) == Ok(Nil)
    }
  }
}

pub fn mysql_transactions_and_errors_integration_test() {
  case suite.is_e2e() {
    False -> Nil
    True -> {
      let assert Ok(Some(config)) = mysql.config_from_environment()

      let assert Ok(conn) = connection.open(config)
      let assert Ok(_) =
        connection.exec(conn, "drop table if exists gdo_issue18_ledger", [])
      let assert Ok(_) =
        connection.exec(
          conn,
          "create table gdo_issue18_ledger (id integer primary key auto_increment, email varchar(255) not null unique, note text not null)",
          [],
        )
      let alias = conn
      let assert Ok(conn) = connection.begin(conn)
      assert connection.in_transaction(alias)
      let assert Ok(_) =
        connection.exec(
          conn,
          "insert into gdo_issue18_ledger (email, note) values (?, ?)",
          [
            Positional(String("committed@example.com")),
            Positional(String("committed")),
          ],
        )
      let assert Ok(conn) = connection.commit(alias)
      assert connection.in_transaction(conn) == False
      let alias = conn
      let assert Ok(conn) = connection.begin(conn)
      assert connection.in_transaction(alias)
      let assert Ok(_) =
        connection.exec(
          conn,
          "insert into gdo_issue18_ledger (email, note) values (?, ?)",
          [
            Positional(String("rolled-back@example.com")),
            Positional(String("rolled back")),
          ],
        )
      let assert Ok(conn) = connection.rollback(alias)
      assert connection.in_transaction(conn) == False
      let assert Error(err) =
        connection.exec(
          conn,
          "insert into gdo_issue18_ledger (email, note) values (?, ?)",
          [
            Positional(String("committed@example.com")),
            Positional(String("duplicate")),
          ],
        )
      let assert Ok(query_result) =
        connection.query_all(
          conn,
          "select email, note from gdo_issue18_ledger order by id",
          [],
        )

      assert result.row_count(query_result) == 1
      let assert error.QueryError(..) = err
      assert error.code(err) != None
      assert error.sqlstate(err) != None
      let alias = conn
      assert connection.close(conn) == Ok(Nil)
      let assert Error(_) = connection.exec(alias, "select 1", [])
      Nil
    }
  }
}
