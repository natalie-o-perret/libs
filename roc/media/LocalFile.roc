import pf.Cmd
import pf.Duration
import pf.OsStr
import pf.Path

LocalFile :: [].{

	## Only pass absolute names to the tools. A leading dash must remain a file name.
	resolve! : Path => Try(OsStr, _)
	resolve! = |path| {
		full = Path.canonicalize!(path)?
		match Path.type!(full)? {
			IsFile => Ok(full.to_os_str())
			_ => Err(NotRegularFile)
		}
	}

	run! : OsStr, List(OsStr), U64 => Try(List(U8), _)
	run! = |program, args, limit| {
		result = Cmd.new(program)
			.args(args)
			.stdin(Null)
			.stdout(Capture)
			.stderr(Capture)
			.timeout(Duration.seconds(30))
			.output_limit(MaxBytes(limit))
			.run!()?
		if result.status != Exited(0) or !result.stderr_bytes.is_empty() {
			return Err(ToolFailed(program, Str.from_utf8_lossy(result.stderr_bytes.take_first(1024))))
		}
		Ok(result.stdout_bytes)
	}
}
