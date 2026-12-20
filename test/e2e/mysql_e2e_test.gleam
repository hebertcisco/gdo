import gdo/connection
import gdo/error
import gdo/result
import gdo/row
import gdo/value.{Int, Named, Positional, String}
import gleam/option.{None, Some}
import support/mysql
import support/suite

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
