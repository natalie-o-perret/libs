## Credentials and private paths never appear in the profile list or argv.
import pf.Env
import pf.OsStr
import pf.Path
import Endpoint
import Settings
import BouncerStore
import irc.Irc

BouncerProfiles :: [].{
	Profile : { name : Str, listen : U16, nick : Str, password : Str, host : Str, port : U16, credential : Str, store : BouncerStore.Store }

	single! : U16, U16, Str, Str => Try(Profile, _)
	single! = |listen, port, nick, password| {
		if port == 0 {
			return Err(InvalidPort)
		}
		host = Endpoint.upstream!({})?
		fallback = if (host.starts_with("tls://")) "" else password
		credential = Settings.upstream_password!(fallback)?
		store = BouncerStore.open!("", nick, port, host)?
		Ok({ name: "", listen, nick, password, host, port, credential, store })
	}

	read! : {} => Try(List(Profile), _)
	read! = |_| {
		text = Env.var!("IRC_BOUNCER_CONFIG")?.to_str_try() ? |_| InvalidProfile
		rows = text.drop_suffix("\n").split_on("\n")
		if rows.len() > 8 {
			return Err(InvalidProfile)
		}
		var $profiles = []
		for row in rows {
			next = profile!(row)?
			if $profiles.any(|prior| overlaps(prior, next)) {
				return Err(DuplicateProfile)
			}
			$profiles = $profiles.append(next)
		}
		Ok($profiles)
	}
}

profile! : Str => Try(BouncerProfiles.Profile, _)
profile! = |row| match row.split_on(" ") {
	[name, local, address, remote, nick] if valid(name) => {
		listen = U16.from_str(local) ? |_| InvalidPort
		port = U16.from_str(remote) ? |_| InvalidPort
		if port == 0 {
			return Err(InvalidPort)
		}
		_ = Irc.Client.start({ nick, user: "roc", real_name: "roc-libs bouncer" })?
		host = Endpoint.upstream_for!(address)?
		password = Settings.credential(Env.var!(OsStr.from_str("IRC_${name}_PASSWORD"))?)?
		credential = match Env.var!(OsStr.from_str("IRC_${name}_UPSTREAM_PASSWORD")) {
			Ok(raw) => Settings.credential(raw)?
			Err(VarNotFound(_)) => ""
			Err(err) => return Err(err)
		}
		store = BouncerStore.open!(name, nick, port, host)?
		Ok({ name, listen, nick, password, host, port, credential, store })
	}
	_ => Err(InvalidProfile)
}

valid : Str -> Bool
valid = |name| name != "" and name != "UPSTREAM" and name.count_utf8_bytes() <= 32
	and name.to_utf8().all(|b| (b >= 'A' and b <= 'Z') or (b >= '0' and b <= '9'))

overlaps : BouncerProfiles.Profile, BouncerProfiles.Profile -> Bool
overlaps = |a, b| {
	if a.name == b.name or (a.listen != 0 and a.listen == b.listen) or Settings.matches(a.password, b.password) {
		return True
	}
	match (a.store, b.store) {
		(Disk(left), Disk(right)) => key(left.path) == key(right.path)
		_ => False
	}
}

key : Path -> Str
key = |path| Path.to_str(path).ok_or("").with_ascii_uppercased()

expect valid("NET2")
expect ["", "UPSTREAM", "A_UPSTREAM", "A B", "a", "A\n", Str.repeat("A", 33)].all(|name| !valid(name))
