import pf.Env
import pf.OsStr

Settings :: [].{
	words : List(OsStr) -> Try(List(Str), [InvalidArguments])
	words = |args| {
		parsed = args.fold(Ok([]), |result, arg| Ok(result?.append(OsStr.to_str_try(arg) ? |_| InvalidArguments)))?
		match parsed {
			["--", .. as rest] => Ok(rest)
			_ => Ok(parsed)
		}
	}
	password! : {} => Try(Str, _)
	password! = |_| {
		credential(Env.var!("IRC_PASSWORD")?)
	}
	upstream_password! : Str => Try(Str, _)
	upstream_password! = |fallback| match Env.var!("IRC_UPSTREAM_PASSWORD") {
		Ok(value) => credential(value)
		Err(VarNotFound(_)) => Ok(fallback)
		Err(err) => Err(err)
	}
	credential : OsStr -> Try(Str, [InvalidPassword])
	credential = |raw| {
		value = raw.to_str_try() ? |_| InvalidPassword
		if value.count_utf8_bytes() < 16 or value.count_utf8_bytes() > 128 {
			return Err(InvalidPassword)
		}
		if Str.to_utf8(value).any(|byte| [0, 10, 13].contains(byte)) {
			return Err(InvalidPassword)
		}
		Ok(value)
	}

	## Compare all 128 slots. This is a local development token, not a password hash.
	matches : Str, Str -> Bool
	matches = |actual, expected| {
		left = Str.to_utf8(actual)
		right = Str.to_utf8(expected)
		difference = List.repeat(0, 128)
			.map_with_index(
				|_, index| left.get(index)
					.ok_or(0)
					.bitwise_xor(right.get(index).ok_or(0)),
			)
			.fold(0.U8, |acc, byte| acc.bitwise_or(byte))
		left.len() == right.len() and right.len() >= 16 and right.len() <= 128 and difference == 0
	}
}

expect Settings.matches("local-test-token", "local-test-token")
expect !Settings.matches("local-test-tokeN", "local-test-token")
expect !Settings.matches("local-test-token\u(0000)", "local-test-token")

expect Settings.credential(OsStr.from_str("upstream-private-token")) == Ok("upstream-private-token")
expect Settings.credential(OsStr.from_str("short")) == Err(InvalidPassword)
expect Settings.credential(OsStr.from_str("upstream-private-token\r")) == Err(InvalidPassword)
