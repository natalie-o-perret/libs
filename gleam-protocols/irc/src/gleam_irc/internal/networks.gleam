//// Decode either the original process environment or isolated TOML tables.
//// A table never inherits settings or secrets from another network.

import gleam/dict.{type Dict}
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import gleam/string
import gleam_irc
import gleam_irc/config
import gleam_irc/internal/journal
import gleam_irc/server
import gleam_irc/transport.{type Binding}
import tom

pub type Profile {
  Profile(
    name: String,
    password: String,
    listen_port: Int,
    binding: Binding,
    host: String,
    port: Int,
    tls: Bool,
    nick: String,
    pass: Option(String),
    ca: Option(String),
    limit: Int,
    client_limit: Int,
    path: Option(String),
  )
}

const settings = [
  "password", "listen_port", "listen_host", "tls_cert", "tls_key",
  "upstream_host", "upstream_port", "upstream_tls", "upstream_nick",
  "upstream_password", "upstream_ca_file", "history_limit", "client_limit",
  "state_file",
]

type Settings =
  Dict(String, String)

@external(erlang, "irc_config_ffi", "read_file")
fn read_file(path: String) -> Result(String, String)

pub fn load() -> Result(List(Profile), String) {
  use path <- result.try(config.optional("IRC_BOUNCER_CONFIG"))
  case path {
    Some(file) -> {
      use text <- result.try(read_file(file))
      parse(text)
    }
    None -> {
      use values <- result.try(
        list.try_fold(settings, dict.new(), fn(values, key) {
          use value <- result.try(config.optional(
            "IRC_" <> string.uppercase(key),
          ))
          case value {
            Some(text) -> Ok(dict.insert(values, key, text))
            None -> Ok(values)
          }
        }),
      )
      use profile <- result.try(decode("", values))
      Ok([profile])
    }
  }
}

pub fn parse(text: String) -> Result(List(Profile), String) {
  use doc <- result.try(
    tom.parse(text) |> result.map_error(fn(_) { "invalid bouncer TOML" }),
  )
  use tables <- result.try(
    case dict.size(doc), tom.get_array(doc, ["network"]) {
      1, Ok([_, ..] as tables) -> Ok(tables)
      _, _ -> Error("expected [[network]] tables")
    },
  )
  use _ <- result.try(case list.length(tables) > 16 {
    True -> Error("too many networks")
    False -> Ok(Nil)
  })
  use profiles <- result.try(list.try_map(tables, profile))
  list.try_fold(profiles, [], fn(others, next) {
    case
      next.pass == Some(next.password)
      || list.any(others, fn(existing) { conflicts(existing, next) })
    {
      True ->
        Error("conflicting IRC networks, credentials, ports or state files")
      False -> Ok(list.append(others, [next]))
    }
  })
}

fn conflicts(a: Profile, b: Profile) -> Bool {
  string.lowercase(a.name) == string.lowercase(b.name)
  || a.password == b.password
  || a.pass == Some(b.password)
  || b.pass == Some(a.password)
  || { a.listen_port != 0 && a.listen_port == b.listen_port }
  || { a.path != None && a.path == b.path }
  || {
    string.lowercase(a.host) == string.lowercase(b.host)
    && a.port == b.port
    && gleam_irc.casefold(a.nick) == gleam_irc.casefold(b.nick)
  }
}

fn profile(entry: tom.Toml) -> Result(Profile, String) {
  use table <- result.try(
    tom.as_table(entry) |> result.map_error(fn(_) { "invalid network table" }),
  )
  use values <- result.try(
    list.try_fold(dict.to_list(table), dict.new(), fn(values, pair) {
      use setting <- result.try(field(pair.0, pair.1))
      Ok(dict.insert(values, setting.0, setting.1))
    }),
  )
  use name <- result.try(required(values, "name"))
  case journal.valid_id(name) {
    True -> decode(name, values)
    False -> Error("invalid network name")
  }
}

fn field(key: String, value: tom.Toml) -> Result(#(String, String), String) {
  let invalid = Error("invalid bouncer config field")
  case key, value {
    "password_env", tom.String(variable)
    | "upstream_password_env", tom.String(variable)
    -> {
      use secret <- result.try(config.environment(variable))
      Ok(#(string.drop_end(key, 4), secret))
    }
    "password", _ | "upstream_password", _ -> invalid
    "upstream_tls", tom.Bool(True) -> Ok(#(key, "true"))
    "upstream_tls", tom.Bool(False) -> Ok(#(key, "false"))
    "listen_port", tom.Int(n)
    | "upstream_port", tom.Int(n)
    | "history_limit", tom.Int(n)
    | "client_limit", tom.Int(n)
    -> Ok(#(key, int.to_string(n)))
    "upstream_tls", _
    | "listen_port", _
    | "upstream_port", _
    | "history_limit", _
    | "client_limit", _
    -> invalid
    _, tom.String(text) if text != "" ->
      case key == "name" || list.contains(settings, key) {
        True -> Ok(#(key, text))
        False -> invalid
      }
    _, _ -> invalid
  }
}

fn required(values: Settings, key: String) -> Result(String, String) {
  dict.get(values, key)
  |> result.map_error(fn(_) { "missing IRC setting " <> key })
}

fn number(
  values: Settings,
  key: String,
  fallback: String,
  low: Int,
  high: Int,
) {
  case dict.get(values, key) |> result.unwrap(fallback) |> int.parse {
    Ok(n) if n >= low && n <= high -> Ok(n)
    _ -> Error("invalid IRC setting " <> key)
  }
}

fn decode(name: String, values: Settings) -> Result(Profile, String) {
  let optional = fn(key) { dict.get(values, key) |> option.from_result }
  use password <- result.try(required(values, "password"))
  use _ <- result.try(gleam_irc.format(gleam_irc.message("PASS", [password])))
  use host <- result.try(required(values, "upstream_host"))
  use port <- result.try(number(values, "upstream_port", "", 1, 65_535))
  use listen_port <- result.try(number(values, "listen_port", "", 0, 65_535))
  use tls <- result.try(case optional("upstream_tls") {
    None | Some("true") -> Ok(True)
    Some("false") if host == "127.0.0.1" -> Ok(False)
    _ -> Error("Only 127.0.0.1 permits IRC_UPSTREAM_TLS=false")
  })
  let nick = option.unwrap(optional("upstream_nick"), "bouncer")
  use _ <- result.try(case server.valid_nick(nick) {
    True -> Ok(Nil)
    False -> Error("invalid IRC_UPSTREAM_NICK")
  })
  let pass = optional("upstream_password")
  use _ <- result.try(case pass {
    None -> Ok("")
    Some(secret) -> gleam_irc.format(gleam_irc.message("PASS", [secret]))
  })
  use limit <- result.try(number(values, "history_limit", "100", 0, 1000))
  use client_limit <- result.try(number(values, "client_limit", "16", 1, 64))
  use binding <- result.try(config.bind(
    optional("listen_host"),
    optional("tls_cert"),
    optional("tls_key"),
  ))
  Ok(Profile(
    name,
    password,
    listen_port,
    binding,
    host,
    port,
    tls,
    nick,
    pass,
    optional("upstream_ca_file"),
    limit,
    client_limit,
    optional("state_file"),
  ))
}
