app [main!] {
	irc: "../main.roc",
	pf: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst",
}

import ClientApp
import Console
import Settings

main! = |args| match Settings.words(args)? {
	["--read-stdin"] => Console.copy!({})
	[port, nick, .. as commands] => ClientApp.run!(U16.from_str(port) ? |_| InvalidPort, nick, commands, Settings.password!({})?)
	_ => Err(Usage("client <port> <nick> [--interactive [channel] | IRC command ...]"))
}
