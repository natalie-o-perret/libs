## Only the native IRC build recognises tls:// endpoints. An unmodified
## basic-cli cannot resolve that prefix, so it cannot fall back to TCP.
import pf.Duration
import pf.Env
import pf.OsStr
import pf.Tcp

Endpoint :: [].{
	client_limit! : {} => Try(U64, _)
	client_limit! = |_| {
		value = U64.from_str(setting!("IRC_CLIENT_LIMIT", "16")?) ? |_| InvalidClientLimit
		if (value >= 1 and value <= 64) Ok(value) else Err(InvalidClientLimit)
	}

	listen! : U16 => Try(Tcp.Listener, _)
	listen! = |port| {
		host = setting!("IRC_LISTEN_HOST", "127.0.0.1")?
		cert = setting!("IRC_TLS_CERT", "")?
		key = setting!("IRC_TLS_KEY", "")?
		ca = setting!("IRC_CLIENT_CA", "")?
		if (cert == "") != (key == "") or (ca != "" and cert == "") {
			return Err(InvalidTlsIdentity)
		}
		Tcp.listen!(address(host, cert != "")?, port, Duration.seconds(2))
	}

	upstream! : {} => Try(Str, _)
	upstream! = |_| upstream_for!(setting!("IRC_UPSTREAM_HOST", "127.0.0.1")?)

	upstream_for! : Str => Try(Str, _)
	upstream_for! = |host| {
		switch = setting!("IRC_UPSTREAM_TLS", "false")?
		cert = setting!("IRC_UPSTREAM_CERT", "")?
		key = setting!("IRC_UPSTREAM_KEY", "")?
		ca = setting!("IRC_UPSTREAM_CA_FILE", "")?
		if (cert == "") != (key == "") or (switch != "true" and (cert != "" or ca != "")) {
			return Err(InvalidTlsIdentity)
		}
		match switch {
			"true" => address(host, True)
			"false" => address(host, False)
			_ => Err(InvalidTlsSetting)
		}
	}

	connect! : U16 => Try(Tcp.Connection, _)
	connect! = |port| connect_to!(upstream!({})?, port)

	connect_to! : Str, U16 => Try(Tcp.Connection, _)
	connect_to! = |host, port| {
		socket = Tcp.connect!(host, port, { connect_timeout: Duration.seconds(5), io_timeout: Duration.seconds(2) })?
		Ok(socket.with_line_limit(4608))
	}
}

setting! : OsStr, Str => Try(Str, _)
setting! = |name, fallback| match Env.var!(name) {
	Err(VarNotFound(_)) => Ok(fallback)
	Err(err) => Err(err)
	Ok(raw) => {
		value = raw.to_str_try() ? |_| InvalidTlsSetting
		if (value == "") Err(InvalidTlsSetting) else Ok(value)
	}
}

address : Str, Bool -> Try(Str, [TlsRequired, InvalidHost])
address = |host, secure| {
	if host == "" or host.count_utf8_bytes() > 255 or host.contains("/") or host.contains("\r") or host.contains("\n") {
		return Err(InvalidHost)
	}
	if secure {
		Ok("tls://${host}")
	} else if host == "127.0.0.1" or host == "::1" {
		Ok(host)
	} else {
		Err(TlsRequired)
	}
}

expect address("127.0.0.1", False) == Ok("127.0.0.1")
expect address("0.0.0.0", False) == Err(TlsRequired)
expect address("irc.example.org", True) == Ok("tls://irc.example.org")
expect address("tls://irc.example.org", True) == Err(InvalidHost)
