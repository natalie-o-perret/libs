## Store one account and endpoint per file in a private directory.
import pf.Env
import pf.File
import pf.Path
import pf.Random
import irc.Irc
import BouncerCursor
import pf.OsStr

BouncerStore :: [].{
	Store : [Memory, Disk({ path : Path, owner : Str, port : U16, network : Str })]
	Loaded : [Fresh, Restore(BouncerCursor.Saved)]
	open! : Str, Str, U16, Str => Try(Store, _)
	open! = |name, owner, port, host| {
		key = if (name == "") "IRC_HISTORY_FILE" else "IRC_${name}_HISTORY_FILE"
		network = if (name == "") prefix(host) else "roc-irc-profile-v1\n${name}\n${host}\n"
		match Env.var!(OsStr.from_str(key)) {
			Err(VarNotFound(_)) => Ok(Memory)
			Err(err) => Err(err)
			Ok(value) => {
				if value.to_str_try().ok_or("") == "" {
					return Err(InvalidHistoryPath)
				}
				raw = Path.absolute!(Path.from_os_str(value))?
				dir = Path.canonicalize!(Path.parent(raw) ? |_| InvalidHistoryPath)?
				file = (Path.filename(raw) ? |_| InvalidHistoryPath).to_str() ? |_| InvalidHistoryPath
				Ok(Disk({ path: Path.join(dir, file), owner, port, network }))
			}
		}
	}

	load! : Store => Try(Loaded, _)
	load! = |store| match store {
		Memory => Ok(Fresh)
		Disk({ path, owner, port, network }) => match Path.type!(path) {
			Err(PathErr(NotFound, _)) => Ok(Fresh)
			Err(err) => Err(err)
			Ok(IsFile) => {
				size = Path.size_in_bytes!(path)?
				if size > Irc.Snapshot.limit {
					return Err(InvalidSnapshot)
				}
				reader = File.open_reader!(path)?
				bytes = reader.read_exactly!(size)?
				if reader.read_up_to!(1) != Err(EndOfInput) {
					return Err(InvalidSnapshot)
				}
				text = Str.from_utf8(bytes) ? |_| InvalidSnapshot
				if !text.starts_with(network) {
					return Err(InvalidSnapshot)
				}
				Ok(Restore(BouncerCursor.decode(owner, port, text.drop_prefix(network))?))
			}
			Ok(_) => Err(InvalidHistoryPath)
		}
	}

	save! : Store, Irc.Bouncer.State, BouncerCursor.Map => Try({}, _)
	save! = |store, core, devices| match store {
		Memory => Ok({})
		Disk({ path, owner, port, network }) => {
			state = { nick: core.upstream.nick, history: core.history, channels: core.channels }
			text = network.concat(BouncerCursor.encode(devices)).concat(Irc.Snapshot.encode(owner, port, state)?)
			if text.count_utf8_bytes() > Irc.Snapshot.limit {
				return Err(InvalidSnapshot)
			}
			seed = Random.seed_u64!()?
			dir = Path.parent(path).ok_or(".")
			temp = Path.join(dir, ".irc-${seed.to_str()}.tmp")
			writer = File.open_writer!(temp, RequireNew, { create_permissions: OwnerOnly })?
			result = replace!(writer, temp, path, text)
			if result.is_err() {
				_ = temp.delete!()
			}
			result
		}
	}
}

replace! : File.Writer, Path, Path, Str => Try({}, _)
replace! = |writer, temp, path, text| {
	_ = writer.write_bytes!(text.to_utf8())?
	_ = writer.flush!()?
	Path.rename!(temp, path)
}

## Existing loopback snapshots have no network header. Never load them
## under a different host or transport even if the nick and port match.
prefix : Str -> Str
prefix = |host| if (host == "127.0.0.1") "" else "roc-irc-network-v1\n${host}\n"

expect prefix("127.0.0.1") == ""
expect prefix("tls://a").starts_with(prefix("tls://ab")) == False
