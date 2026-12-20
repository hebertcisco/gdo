import envoy
import gdo/connection
import gleam/option.{type Option, None, Some}
import gleam/string
import gleam/uri

pub fn config_from_environment() -> Result(
  Option(connection.ConnectionConfig),
  String,
) {
  case envoy.get("MYSQL_URL") {
    Ok(url) -> config_from_url(url) |> result_map_some
    Error(_) -> Ok(None)
  }
}

pub fn config_from_url(
  url: String,
) -> Result(connection.ConnectionConfig, String) {
  case uri.parse(url) {
    Error(_) -> Error("MYSQL_URL is not a valid URL.")
    Ok(uri.Uri(
      scheme: Some(scheme),
      userinfo: Some(userinfo),
      host: Some(host),
      port:,
      path:,
      ..,
    )) ->
      case scheme == "mysql" || scheme == "mariadb" {
        False -> Error("MYSQL_URL must use the mysql:// or mariadb:// scheme.")
        True -> parse_authority(userinfo, host, port, path)
      }
    Ok(_) ->
      Error("MYSQL_URL must include credentials, host, and database path.")
  }
}

fn parse_authority(
  userinfo: String,
  host: String,
  port: Option(Int),
  path: String,
) -> Result(connection.ConnectionConfig, String) {
  case string.split_once(userinfo, on: ":") {
    Error(_) ->
      Error("MYSQL_URL credentials must include username and password.")
    Ok(#(encoded_username, encoded_password)) ->
      case
        uri.percent_decode(encoded_username),
        uri.percent_decode(encoded_password)
      {
        Ok(username), Ok(password) ->
          parse_database(username, password, host, port, path)
        _, _ -> Error("MYSQL_URL credentials contain invalid percent encoding.")
      }
  }
}

fn parse_database(
  username: String,
  password: String,
  host: String,
  port: Option(Int),
  path: String,
) -> Result(connection.ConnectionConfig, String) {
  case string.starts_with(path, "/") {
    False -> Error("MYSQL_URL must include a database path.")
    True ->
      case uri.percent_decode(string.drop_start(path, 1)) {
        Error(_) ->
          Error("MYSQL_URL database contains invalid percent encoding.")
        Ok(database) ->
          case string.is_empty(database) {
            True -> Error("MYSQL_URL database path cannot be empty.")
            False -> {
              let port = case port {
                Some(port) -> port
                None -> 3306
              }
              Ok(
                connection.mysql(host, port, database, username, password)
                |> connection.with_option("connect_timeout", "2000")
                |> connection.with_option("query_timeout", "2000"),
              )
            }
          }
      }
  }
}

fn result_map_some(
  result: Result(connection.ConnectionConfig, String),
) -> Result(Option(connection.ConnectionConfig), String) {
  case result {
    Ok(config) -> Ok(Some(config))
    Error(message) -> Error(message)
  }
}
