## Store one account and endpoint per file in a private directory.
import pf.Env
import pf.File
import pf.Path
import pf.Random
import irc.Irc

BouncerStore :: [].{
	Store : [Memory, Disk({ path : Path, owner : Str, port : U16 })]
	Loaded : [Fresh, Restore(Irc.Snapshot.State)]
	open! : Str, U16 => Try(Store, _)
	open! = |owner, port| match Env.var!("IRC_HISTORY_FILE") {
		Err(VarNotFound(_)) => Ok(Memory)
		Err(err) => Err(err)
		Ok(value) => {
			if value.to_str_try().ok_or("") == "" {
				return Err(InvalidHistoryPath)
			}
			Ok(Disk({ path: Path.absolute!(Path.from_os_str(value))?, owner, port }))
		}
	}

	load! : Store => Try(Loaded, _)
	load! = |store| match store {
		Memory => Ok(Fresh)
		Disk({ path, owner, port }) => match Path.type!(path) {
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
				Ok(Restore(Irc.Snapshot.decode(owner, port, text)?))
			}
			Ok(_) => Err(InvalidHistoryPath)
		}
	}

	update! : Store, Irc.Bouncer.State, Irc.Bouncer.State => Try({}, _)
	update! = |store, previous, next| {
		if previous.history == next.history and previous.channels == next.channels and previous.upstream.nick == next.upstream.nick {
			return Ok({})
		}
		save!(store, next)
	}

	save! : Store, Irc.Bouncer.State => Try({}, _)
	save! = |store, core| match store {
		Memory => Ok({})
		Disk({ path, owner, port }) => {
			state = { nick: core.upstream.nick, history: core.history, channels: core.channels }
			text = Irc.Snapshot.encode(owner, port, state)?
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
