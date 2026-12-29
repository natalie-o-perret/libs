app [main!] {
	api: "../../roc/api-docs/main.roc",
	data: "../../roc/data/main.roc",
	ftp: "../../roc/protocols/ftp/main.roc",
	http: "../../roc/protocols/http/main.roc",
	irc: "../../roc/protocols/irc/main.roc",
	mail: "../../roc/protocols/mail/main.roc",
	pf: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst",
	sftp: "../../roc/protocols/sftp/main.roc",
	torrent: "../../roc/protocols/torrent/main.roc",
	ui: "../../roc/tui/main.roc",
}

import pf.OsStr
import pf.Monotonic
import pf.Stdout
import Documents

# Receive the fixture at runtime. Time only warmed operations and the loop,
# consuming every result. The driver checks the full projected result.
main! : List(OsStr) => Try({}, _)
main! = |args| {
	(id, raw, count) = match args {
		[a, b, c] => (a, b, c)
		_ => return Err(Usage)
	}
	s = raw.to_str_try() ? |_| Usage
	n = U64.from_str(count.to_str_try().ok_or("")) ? |_| Usage
	run!(s, n, Documents.operation(id.to_str_try().ok_or("")))
}

run! : Str, U64, (Str -> Str) => Try({}, _)
run! = |s, n, work| {
	result = work(s)
	if result == "ERROR" {
		return Err(InvalidFixture)
	}
	inputs = List.repeat(s, n)
	start = Monotonic.now!()
	total = inputs.fold(0, |acc, input| acc + work(input).count_utf8_bytes())
	elapsed = start.elapsed!().to_nanos()
	if total != result.count_utf8_bytes() * n {
		return Err(Inconsistent)
	}
	Stdout.line!(elapsed.to_str())?
	Stdout.write_bytes!(result.to_utf8())
}
