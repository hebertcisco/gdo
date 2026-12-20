import gdo
import gdo/connection
import gdo/decode
import gdo/driver
import gdo/error
import gdo/result
import gdo/row
import gdo/statement
import gdo/value.{Int, Named, Null, Positional, String}
import gleam/list
import gleam/option.{None, Some}
import gleeunit
import support/mysql
import support/suite

pub fn main() -> Nil {
  gleeunit.main()
}

pub fn package_name_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      assert gdo.package_name == "gdo"
      Nil
    }
  }
}

pub fn open_sqlite_connection_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(conn) = gdo.open_sqlite(":memory:")
      assert driver.name(connection.driver(conn)) == "sqlite"
      assert connection.database(conn) == ":memory:"
      assert connection.in_transaction(conn) == False
      Nil
    }
  }
}

pub fn sqlite_config_aliases_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let config = gdo.sqlite_config(":memory:")
      let assert Ok(conn) = config |> connection.open

      assert connection.database(conn) == ":memory:"
      assert connection.sqlite_config(":memory:")
        == connection.sqlite(":memory:")
      assert connection.config_driver(config) == driver.Sqlite
      assert connection.config_target(config)
        == driver.EmbeddedDatabase(":memory:")
      Nil
    }
  }
}

pub fn mysql_config_aliases_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let config =
        gdo.mysql_config("db.internal", 3306, "app", "root", "secret")
        |> connection.with_option("connect_timeout", "2000")

      assert connection.mysql_config(
          "db.internal",
          3306,
          "app",
          "root",
          "secret",
        )
        == connection.mysql("db.internal", 3306, "app", "root", "secret")
      assert connection.config_driver(config) == driver.MySql
      assert connection.config_options(config) == [#("connect_timeout", "2000")]
      assert connection.config_target(config)
        == driver.ServerDatabase(driver.NetworkEndpoint(
          host: "db.internal",
          port: 3306,
          database: "app",
          authentication: driver.UsernameAndPassword(
            username: "root",
            password: "secret",
          ),
          tls: driver.DisableTls,
        ))
      Nil
    }
  }
}

pub fn mysql_url_config_parsing_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(config) =
        mysql.config_from_url(
          "mysql://gdo:p%40ss%3Aword@127.0.0.1:3307/gdo_test",
        )
      assert connection.config_driver(config) == driver.MySql
      assert connection.config_target(config)
        == driver.ServerDatabase(driver.NetworkEndpoint(
          host: "127.0.0.1",
          port: 3307,
          database: "gdo_test",
          authentication: driver.UsernameAndPassword(
            username: "gdo",
            password: "p@ss:word",
          ),
          tls: driver.DisableTls,
        ))
      Nil
    }
  }
}

pub fn mysql_url_config_default_port_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(config) =
        mysql.config_from_url("mysql://gdo:dev@localhost/gdo")
      let assert driver.ServerDatabase(driver.NetworkEndpoint(port: port, ..)) =
        connection.config_target(config)
      assert port == 3306
      Nil
    }
  }
}

pub fn mysql_url_config_rejects_missing_database_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Error(_) = mysql.config_from_url("mysql://gdo:dev@localhost/")
      Nil
    }
  }
}

pub fn server_connection_config_building_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let config =
        connection.server(
          driver.Sqlite,
          "db.internal",
          3306,
          "app",
          connection.username_and_password("root", "secret"),
          connection.require_tls(),
        )
        |> connection.with_option("pool_size", "10")

      assert connection.config_driver(config) == driver.Sqlite
      assert connection.config_options(config) == [#("pool_size", "10")]
      assert connection.config_target(config)
        == driver.ServerDatabase(driver.NetworkEndpoint(
          host: "db.internal",
          port: 3306,
          database: "app",
          authentication: driver.UsernameAndPassword(
            username: "root",
            password: "secret",
          ),
          tls: driver.RequireTls,
        ))
      Nil
    }
  }
}

pub fn reject_invalid_server_connection_config_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let config =
        connection.server(
          driver.Sqlite,
          "   ",
          3306,
          "app",
          connection.no_authentication(),
          connection.disable_tls(),
        )

      let assert Error(err) = connection.open(config)
      assert error.message(err) == "Host cannot be empty."
      Nil
    }
  }
}

pub fn reject_invalid_server_authentication_config_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let config =
        connection.server(
          driver.Sqlite,
          "db.internal",
          3306,
          "app",
          connection.username_and_password("   ", "secret"),
          connection.disable_tls(),
        )

      let assert Error(err) = connection.open(config)
      assert error.message(err) == "Username cannot be empty."
      Nil
    }
  }
}

pub fn sqlite_driver_capabilities_foundation_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let capabilities = driver.capabilities(driver.Sqlite)

      assert list.contains(capabilities, driver.SupportsTransactions)
      assert list.contains(capabilities, driver.SupportsLastInsertId)
      assert list.contains(capabilities, driver.SupportsEmbeddedConnections)
      assert driver.supports(driver.Sqlite, driver.SupportsNetworkConnections)
        == False
      Nil
    }
  }
}

pub fn mysql_driver_capabilities_foundation_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let capabilities = driver.capabilities(driver.MySql)

      assert list.contains(capabilities, driver.SupportsTransactions)
      assert list.contains(capabilities, driver.SupportsLastInsertId)
      assert list.contains(capabilities, driver.SupportsNetworkConnections)
      assert list.contains(capabilities, driver.SupportsAuthentication)
      assert list.contains(capabilities, driver.SupportsTlsConfiguration)
      assert driver.supports(driver.MySql, driver.SupportsEmbeddedConnections)
        == False
      Nil
    }
  }
}

pub fn reject_empty_database_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Error(err) = gdo.open_sqlite("   ")
      assert error.message(err) == "Database cannot be empty."
      Nil
    }
  }
}

pub fn connection_transaction_lifecycle_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(conn) = gdo.open_sqlite(":memory:")
      let assert Ok(conn) = connection.begin(conn)
      assert connection.in_transaction(conn)

      let assert Ok(conn) = connection.commit(conn)
      assert connection.in_transaction(conn) == False
      Nil
    }
  }
}

pub fn statement_rejects_mixed_placeholders_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Error(err) =
        statement.prepare("select * from users where id = ? and email = :email")

      assert error.message(err)
        == "Cannot mix positional and named parameters in the same statement."
      Nil
    }
  }
}

pub fn statement_validates_named_params_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(stmt) =
        statement.prepare("select * from users where email = :email")

      assert statement.validate_params(stmt, [Named("email", Int(1))])
        == Ok(Nil)
      Nil
    }
  }
}

pub fn statement_validates_parameter_counts_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(positional) = statement.prepare("select ? + ?")
      let assert Error(_) =
        statement.validate_params(positional, [Positional(Int(1))])
      let assert Error(_) =
        statement.validate_params(positional, [
          Positional(Int(1)),
          Positional(Int(2)),
          Positional(Int(3)),
        ])
      let assert Ok(named) = statement.prepare("select :left + :right")
      let assert Error(_) =
        statement.validate_params(named, [Named("left", Int(1))])
      let assert Error(_) =
        statement.validate_params(named, [
          Named("left", Int(1)),
          Named("right", Int(2)),
          Named("extra", Int(3)),
        ])
      Nil
    }
  }
}

pub fn sqlite_named_parameter_order_and_repeats_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(conn) = gdo.open_sqlite(":memory:")
      let assert Ok(stmt) =
        connection.prepare(
          conn,
          "select :second as second, :first as first, :first + :first as repeated",
        )
      let assert Ok(Some(current)) =
        statement.query_one(stmt, [
          Named("first", Int(7)),
          Named("second", Int(3)),
        ])
      assert row.get_at(current, 0) == Ok(Int(3))
      assert row.get_at(current, 1) == Ok(Int(7))
      assert row.get_at(current, 2) == Ok(Int(14))
      let assert Ok(_) = connection.close(conn)
      Nil
    }
  }
}

pub fn statement_rejects_wrong_param_style_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(stmt) =
        statement.prepare("select * from users where email = :email")

      let assert Error(err) =
        statement.validate_params(stmt, [Positional(Int(1))])
      assert error.message(err)
        == "Named statements require named parameters only."
      Nil
    }
  }
}

pub fn statement_ignores_placeholders_inside_single_quotes_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(stmt) =
        statement.prepare("select '?' as marker, ':name' as label")

      assert statement.placeholder_style(stmt) == statement.NoParameters
      Nil
    }
  }
}

pub fn statement_ignores_placeholders_inside_comments_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(stmt) =
        statement.prepare(
          "select 1 -- ? :ignored\nfrom users /* :still_ignored ? */ where id = ?",
        )

      assert statement.placeholder_style(stmt) == statement.PositionalParameters
      Nil
    }
  }
}

pub fn statement_detects_named_placeholders_only_in_sql_context_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(stmt) =
        statement.prepare(
          "select ':' as prefix, name from users where email = :email",
        )

      assert statement.placeholder_style(stmt) == statement.NamedParameters
      Nil
    }
  }
}

pub fn statement_handles_mysql_quoting_and_hash_comments_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(stmt) =
        statement.prepare(
          "select `:identifier` from users where note = 'escaped\\':ignored' # :comment ?\n and id = :id",
        )
      assert statement.placeholder_style(stmt) == statement.NamedParameters
      assert statement.named_parameter_order(statement.sql(stmt)) == ["id"]
      assert statement.validate_params(stmt, [Named("id", Int(1))]) == Ok(Nil)
      Nil
    }
  }
}

pub fn statement_ignores_unterminated_mysql_quoted_regions_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(backtick) = statement.prepare("select `:ignored ?")
      let assert Ok(comment) = statement.prepare("select 1 # :ignored ?")
      let assert Ok(quoted) = statement.prepare("select 'escaped\\':ignored ?")
      assert statement.placeholder_style(backtick) == statement.NoParameters
      assert statement.placeholder_style(comment) == statement.NoParameters
      assert statement.placeholder_style(quoted) == statement.NoParameters
      Nil
    }
  }
}

pub fn statement_rejects_mixed_placeholders_outside_strings_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Error(err) =
        statement.prepare(
          "select ':ignored' as literal from users where id = ? and email = :email",
        )

      assert error.message(err)
        == "Cannot mix positional and named parameters in the same statement."
      Nil
    }
  }
}

pub fn row_access_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let current_row = row.new([#("id", Int(10)), #("name", Int(20))])

      assert row.column_count(current_row) == 2
      assert row.get(current_row, "id") == Ok(Int(10))
      assert row.get_at(current_row, 1) == Ok(Int(20))
      Nil
    }
  }
}

pub fn row_decode_map2_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let current_row = row.new([#("id", Int(10)), #("name", String("Ana"))])
      let decoder =
        decode.map2(
          decode.column("id", using: decode.int()),
          decode.column("name", using: decode.string()),
          with: fn(id, name) { #(id, name) },
        )

      assert decode.decode(current_row, using: decoder) == Ok(#(10, "Ana"))
      Nil
    }
  }
}

pub fn row_decode_nullable_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let current_row = row.new([#("nickname", Null)])
      let decoder =
        decode.column("nickname", using: decode.nullable(decode.string()))

      assert decode.decode(current_row, using: decoder) == Ok(None)
      Nil
    }
  }
}

pub fn row_decode_type_error_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let current_row = row.new([#("active", String("yes"))])
      let decoder = decode.column("active", using: decode.bool())

      let assert Error(err) = decode.decode(current_row, using: decoder)
      assert error.message(err) == "Expected bool but found string"
      Nil
    }
  }
}

pub fn execution_result_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let current_result =
        result.execution_result(rows_affected: 3, last_insert_id: Some(42))

      assert result.rows_affected(current_result) == 3
      assert result.last_insert_id(current_result) == Some(42)
      Nil
    }
  }
}

pub fn empty_query_result_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let current_result = result.empty_query_result()

      assert result.row_count(current_result) == 0
      assert result.first(current_result) == None
      assert result.rows(current_result) == []
      Nil
    }
  }
}

pub fn query_result_with_rows_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let first_row = row.new([#("id", Int(1))])
      let second_row = row.new([#("id", Int(2))])
      let current_result = result.query_result([first_row, second_row])

      assert result.row_count(current_result) == 2
      assert result.first(current_result) == Some(first_row)
      assert result.rows(current_result) == [first_row, second_row]
      Nil
    }
  }
}

pub fn statement_exec_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(stmt) = statement.prepare("update users set active = ?")
      let assert Error(exec_error) =
        statement.exec(stmt, [Positional(Int(1))])
      let assert Error(query_error) = statement.query_all(stmt, [])

      assert error.message(exec_error)
        == "A connection-bound statement is required before execution."
      assert error.message(query_error)
        == "A connection-bound statement is required before querying."
      Nil
    }
  }
}

pub fn statement_query_apis_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(conn) = gdo.open_sqlite(":memory:")
      let assert Ok(_) =
        connection.exec(
          conn,
          "create table users (id integer primary key, name text)",
          [],
        )
      let assert Ok(_) =
        connection.exec(conn, "insert into users (id, name) values (?, ?)", [
          Positional(Int(1)),
          Positional(String("Ana")),
        ])
      let assert Ok(stmt) =
        connection.prepare(conn, "select id, name from users where id = ?")
      let assert Ok(query_result) =
        statement.query_all(stmt, [Positional(Int(1))])
      let assert Ok(Some(current_row)) =
        statement.query_one(stmt, [Positional(Int(1))])

      assert result.row_count(query_result) == 1
      assert row.get_at(current_row, 0) == Ok(Int(1))
      assert row.get_at(current_row, 1) == Ok(String("Ana"))
      Nil
    }
  }
}

pub fn statement_query_as_helpers_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(conn) = gdo.open_sqlite(":memory:")
      let assert Ok(_) =
        connection.exec(
          conn,
          "create table users (id integer primary key, name text)",
          [],
        )
      let assert Ok(_) =
        connection.exec(conn, "insert into users (id, name) values (?, ?)", [
          Positional(Int(1)),
          Positional(String("Ana")),
        ])
      let assert Ok(stmt) =
        connection.prepare(conn, "select id, name from users where id = ?")
      let decoder =
        decode.map2(
          decode.column_at(0, using: decode.int()),
          decode.column_at(1, using: decode.string()),
          with: fn(id, name) { #(id, name) },
        )

      let assert Ok([#(1, "Ana")]) =
        statement.query_all_as(stmt, [Positional(Int(1))], using: decoder)
      let assert Ok(Some(#(1, "Ana"))) =
        statement.query_one_as(stmt, [Positional(Int(1))], using: decoder)
      Nil
    }
  }
}

pub fn connection_exec_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(conn) = gdo.open_sqlite(":memory:")
      let assert Ok(_) =
        connection.exec(
          conn,
          "create table users (id integer primary key, active integer)",
          [],
        )
      let assert Ok(exec_result) =
        connection.exec(conn, "insert into users (id, active) values (?, ?)", [
          Positional(Int(1)),
          Positional(Int(1)),
        ])

      assert result.rows_affected(exec_result) == 1
      assert result.last_insert_id(exec_result) == Some(1)
      assert connection.last_insert_id(conn) == Some(1)
      Nil
    }
  }
}

pub fn connection_exec_reports_sql_errors_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(conn) = gdo.open_sqlite(":memory:")
      let assert Error(err) = connection.exec(conn, "this is not valid sql", [])
      let assert error.QueryError(..) = err
      assert error.code(err) != None
      assert error.details(err) != []
      Nil
    }
  }
}

pub fn connection_close_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(conn) = gdo.open_sqlite(":memory:")
      assert connection.close(conn) == Ok(Nil)
      Nil
    }
  }
}

pub fn connection_query_apis_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(conn) = gdo.open_sqlite(":memory:")
      let assert Ok(_) =
        connection.exec(
          conn,
          "create table users (id integer primary key, name text)",
          [],
        )
      let assert Ok(_) =
        connection.exec(conn, "insert into users (id, name) values (?, ?)", [
          Positional(Int(1)),
          Positional(String("Ana")),
        ])
      let assert Ok(query_result) =
        connection.query_all(conn, "select id, name from users where id = ?", [
          Positional(Int(1)),
        ])
      let assert Ok(Some(current_row)) =
        connection.query_one(conn, "select id, name from users where id = ?", [
          Positional(Int(1)),
        ])

      assert result.row_count(query_result) == 1
      assert row.get_at(current_row, 0) == Ok(Int(1))
      assert row.get_at(current_row, 1) == Ok(String("Ana"))
      Nil
    }
  }
}

pub fn connection_prepare_uses_driver_contract_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(conn) = gdo.open_sqlite(":memory:")
      let assert Ok(_) =
        connection.exec(
          conn,
          "create table users (id integer primary key, email text)",
          [],
        )
      let assert Ok(_) =
        connection.exec(conn, "insert into users (id, email) values (?, ?)", [
          Positional(Int(1)),
          Positional(String("ana@example.com")),
        ])
      let assert Ok(stmt) =
        connection.prepare(
          conn,
          "select id, email from users where email = :email",
        )
      let assert Ok(query_result) =
        statement.query_all(stmt, [Named("email", String("ana@example.com"))])

      assert statement.placeholder_style(stmt) == statement.NamedParameters
      assert result.row_count(query_result) == 1
      Nil
    }
  }
}

pub fn connection_query_as_helpers_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(conn) = gdo.open_sqlite(":memory:")
      let assert Ok(_) =
        connection.exec(
          conn,
          "create table users (id integer primary key, name text)",
          [],
        )
      let assert Ok(_) =
        connection.exec(conn, "insert into users (id, name) values (?, ?)", [
          Positional(Int(1)),
          Positional(String("Ana")),
        ])
      let decoder =
        decode.map2(
          decode.column_at(0, using: decode.int()),
          decode.column_at(1, using: decode.string()),
          with: fn(id, name) { #(id, name) },
        )

      let assert Ok([#(1, "Ana")]) =
        connection.query_all_as(
          conn,
          "select id, name from users where id = ?",
          [Positional(Int(1))],
          using: decoder,
        )
      let assert Ok(Some(#(1, "Ana"))) =
        connection.query_one_as(
          conn,
          "select id, name from users where id = ?",
          [Positional(Int(1))],
          using: decoder,
        )
      Nil
    }
  }
}

pub fn connection_query_as_propagates_decode_errors_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(conn) = gdo.open_sqlite(":memory:")
      let assert Ok(_) =
        connection.exec(
          conn,
          "create table users (id integer primary key, name text)",
          [],
        )
      let assert Ok(_) =
        connection.exec(conn, "insert into users (id, name) values (?, ?)", [
          Positional(Int(1)),
          Positional(String("Ana")),
        ])
      let decoder =
        decode.map2(
          decode.column_at(0, using: decode.int()),
          decode.column_at(1, using: decode.bool()),
          with: fn(id, active) { #(id, active) },
        )

      let assert Error(err) =
        connection.query_one_as(
          conn,
          "select id, name from users where id = ?",
          [Positional(Int(1))],
          using: decoder,
        )

      let assert error.DecodeError(_) = err
      Nil
    }
  }
}

pub fn root_exec_and_query_helpers_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let database = sqlite_test_database("root-test")
      let assert Ok(_) =
        gdo.exec_sqlite(
          database,
          "drop table if exists users; create table users (id integer primary key, name text)",
          [],
        )
      let assert Ok(exec_result) =
        gdo.exec_sqlite(database, "insert into users (id, name) values (?, ?)", [
          Positional(Int(1)),
          Positional(String("Ana")),
        ])
      let assert Ok(query_result) =
        gdo.query_all_sqlite(
          database,
          "select id, name from users where id = ?",
          [
            Positional(Int(1)),
          ],
        )
      let assert Ok(Some(current_row)) =
        gdo.query_one_sqlite(
          database,
          "select id, name from users where id = ?",
          [
            Positional(Int(1)),
          ],
        )

      assert result.rows_affected(exec_result) == 1
      assert result.row_count(query_result) == 1
      assert row.get_at(current_row, 0) == Ok(Int(1))
      assert row.get_at(current_row, 1) == Ok(String("Ana"))
      Nil
    }
  }
}

pub fn root_query_as_helpers_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let database = sqlite_test_database("root-query-as")
      let assert Ok(_) =
        gdo.exec_sqlite(
          database,
          "drop table if exists users; create table users (id integer primary key, name text)",
          [],
        )
      let assert Ok(_) =
        gdo.exec_sqlite(database, "insert into users (id, name) values (?, ?)", [
          Positional(Int(1)),
          Positional(String("Ana")),
        ])
      let decoder =
        decode.map2(
          decode.column_at(0, using: decode.int()),
          decode.column_at(1, using: decode.string()),
          with: fn(id, name) { #(id, name) },
        )

      let assert Ok([#(1, "Ana")]) =
        gdo.query_all_sqlite_as(
          database,
          "select id, name from users where id = ?",
          [Positional(Int(1))],
          using: decoder,
        )
      let assert Ok(Some(#(1, "Ana"))) =
        gdo.query_one_sqlite_as(
          database,
          "select id, name from users where id = ?",
          [Positional(Int(1))],
          using: decoder,
        )
      Nil
    }
  }
}

pub fn root_sqlite_one_shot_errors_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let database = sqlite_test_database("root-one-shot-errors")
      let assert Error(_) =
        gdo.exec_sqlite(database, "insert into missing_table values (1)", [])
      let assert Error(_) =
        gdo.query_one_sqlite(database, "select * from missing_table", [])
      let assert Error(_) =
        gdo.query_all_sqlite(database, "select * from missing_table", [])
      let decoder =
        decode.map2(
          decode.column_at(0, using: decode.int()),
          decode.column_at(1, using: decode.string()),
          with: fn(id, name) { #(id, name) },
        )
      let assert Error(_) =
        gdo.query_one_sqlite_as(
          database,
          "select * from missing_table",
          [],
          using: decoder,
        )
      let assert Error(_) =
        gdo.query_all_sqlite_as(
          database,
          "select * from missing_table",
          [],
          using: decoder,
        )

      // Repeated calls against the same file must release their handles so a
      // subsequent transaction can run normally.
      let assert Ok(_) =
        gdo.exec_sqlite(
          database,
          "drop table if exists lock_check; create table lock_check (id integer)",
          [],
        )
      let assert Ok(conn) = gdo.open_sqlite(database)
      let assert Ok(_) = connection.begin(conn)
      let assert Ok(_) = connection.rollback(conn)
      let assert Ok(_) = connection.close(conn)
      Nil
    }
  }
}

pub fn sqlite_transaction_commit_persists_rows_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(conn) = gdo.open_sqlite(":memory:")
      let assert Ok(_) =
        connection.exec(
          conn,
          "create table users (id integer primary key, name text)",
          [],
        )
      let assert Ok(conn) = connection.begin(conn)
      let assert Ok(_) =
        connection.exec(conn, "insert into users (id, name) values (?, ?)", [
          Positional(Int(1)),
          Positional(String("Ana")),
        ])
      let assert Ok(conn) = connection.commit(conn)
      let assert Ok(Some(current_row)) =
        connection.query_one(conn, "select id, name from users where id = ?", [
          Positional(Int(1)),
        ])

      assert row.get_at(current_row, 0) == Ok(Int(1))
      assert row.get_at(current_row, 1) == Ok(String("Ana"))
      Nil
    }
  }
}

pub fn sqlite_transaction_rollback_discards_rows_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(conn) = gdo.open_sqlite(":memory:")
      let assert Ok(_) =
        connection.exec(
          conn,
          "create table users (id integer primary key, name text)",
          [],
        )
      let assert Ok(conn) = connection.begin(conn)
      let assert Ok(_) =
        connection.exec(conn, "insert into users (id, name) values (?, ?)", [
          Positional(Int(1)),
          Positional(String("Ana")),
        ])
      let assert Ok(conn) = connection.rollback(conn)
      let assert Ok(query_result) =
        connection.query_all(conn, "select id, name from users where id = ?", [
          Positional(Int(1)),
        ])

      assert result.row_count(query_result) == 0
      Nil
    }
  }
}

pub fn sqlite_transaction_lifecycle_is_shared_across_aliases_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(original) = gdo.open_sqlite(":memory:")
      let alias = original
      let assert Ok(active) = connection.begin(original)
      assert connection.in_transaction(alias)
      assert connection.in_transaction(active)
      let assert Error(_) = connection.begin(alias)
      let assert Ok(committed) = connection.commit(alias)
      assert connection.in_transaction(active) == False
      assert connection.in_transaction(committed) == False

      let assert Ok(active_again) = connection.begin(alias)
      assert connection.in_transaction(original)
      let assert Ok(rolled_back) = connection.rollback(original)
      assert connection.in_transaction(active_again) == False
      assert connection.in_transaction(rolled_back) == False
      Nil
    }
  }
}

pub fn sqlite_close_is_shared_across_aliases_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(original) = gdo.open_sqlite(":memory:")
      let alias = original
      let assert Ok(_) = connection.close(original)
      let assert Error(_) = connection.exec(alias, "select 1", [])
      let assert Error(_) = connection.close(alias)
      assert connection.in_transaction(alias) == False
      Nil
    }
  }
}

pub fn sqlite_transaction_backend_failures_use_transaction_error_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(conn) = gdo.open_sqlite(":memory:")
      let assert Ok(_) = connection.exec(conn, "BEGIN", [])
      let assert Error(err) = connection.begin(conn)
      let assert error.TransactionError(_) = err
      Nil
    }
  }
}

pub fn sqlite_last_insert_id_without_insert_is_none_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      let assert Ok(conn) = gdo.open_sqlite(":memory:")
      assert connection.last_insert_id(conn) == None
      Nil
    }
  }
}

pub fn sqlite_driver_contract_conformance_test() {
  case suite.is_unit() {
    False -> Nil
    True -> {
      assert_driver_contract_conformance(connection.sqlite(":memory:"))
      Nil
    }
  }
}

fn assert_driver_contract_conformance(config: connection.ConnectionConfig) {
  let assert Ok(conn) = connection.open(config)
  let assert Ok(_) =
    connection.exec(
      conn,
      "create table users (id integer primary key, name text not null)",
      [],
    )
  let assert Ok(exec_result) =
    connection.exec(conn, "insert into users (id, name) values (?, ?)", [
      Positional(Int(1)),
      Positional(String("Ana")),
    ])
  let assert Ok(Some(current_row)) =
    connection.query_one(conn, "select id, name from users where id = ?", [
      Positional(Int(1)),
    ])

  assert result.rows_affected(exec_result) == 1
  assert row.get_at(current_row, 0) == Ok(Int(1))
  assert row.get_at(current_row, 1) == Ok(String("Ana"))
  assert connection.close(conn) == Ok(Nil)
}

fn sqlite_test_database(name: String) -> String {
  "/tmp/gdo-" <> name <> ".sqlite"
}
