## basic-cli has blocking stdin. A second copy of this executable forwards bytes
## through a pipe, allowing TCP reads, PING and user input to progress together.
import pf.Cmd
import pf.Duration
import pf.Env
import pf.Path
import pf.Stdin
import pf.Stdout

Console :: [].{
	start! : {} => Try(Cmd.Child, _)
	start! = |_| {
		program = Path.to_os_str(Env.exe_path!()?)
		# "roc run" uses a temporary launcher that cannot be reused.
		reader = if program.to_str_try().ok_or("").ends_with(".roc") {
			vars = Env.dict!().keep_if(|(name, _)| ["HOME", "PATH", "XDG_CACHE_HOME", "TMPDIR"].contains(name.to_str_try().ok_or("")))
			Cmd.new("roc")
				.args([Env.program_name!()?, "--", "--read-stdin"])
				.clear_envs()
				.envs(vars)
				.manage_tree(True)
		} else {
			Cmd.new(program).args(["--read-stdin"]).clear_envs()
		}
		reader
			.stdin(Inherit)
			.stdout(Pipe)
			.stderr(Inherit)
			.pending_limit(65536)
			.spawn!()
	}

	copy! : {} => Try({}, _)
	copy! = |_| match Stdin.bytes!() {
		Ok(bytes) => {
			_ = Stdout.write_bytes!(bytes)?
			copy!({})
		}
		Err(EndOfInput) => Ok({})
		Err(err) => Err(err)
	}

	## Keep split UTF-8 bytes intact and limit unfinished lines.
	Input : [Idle(List(U8)), Line(Str, List(U8)), Ended]
	next! : Cmd.Child, List(U8) => Try(Input, _)
	next! = |child, pending| match pending.find_first_index(|byte| byte == 10) {
		Ok(end) => line(pending.take_first(end), pending.drop_first(end + 1))
		Err(_) if pending.len() > 512 => Err(InputTooLong)
		Err(_) => match child.read!(Duration.zero) {
			Ok(Stdout(chunk)) => next!(child, pending.concat(chunk))
			Ok(Stderr(_)) => Err(ReaderFailed)
			Err(CmdErr(IOErr(TimedOut))) => Ok(Idle(pending))
			Err(EndOfInput) => {
				output = child.wait!()?
				_ = output.require_success()?
				if pending.is_empty() {
					return Ok(Ended)
				}
				line(pending, [])
			}
			Err(err) => Err(err)
		}
	}
}

line : List(U8), List(U8) -> Try(Console.Input, [InputTooLong, InvalidText])
line = |bytes, rest| {
	if bytes.len() > 512 {
		return Err(InputTooLong)
	}
	text = Str.from_utf8(bytes) ? |_| InvalidText
	Ok(Line(text.drop_suffix("\r"), rest))
}

expect line("héllo\r".to_utf8(), [1]) == Ok(Line("héllo", [1]))
expect line([255], []) == Err(InvalidText)
expect line(List.repeat(32, 513), []) == Err(InputTooLong)
