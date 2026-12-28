## Enumerate regular files and read a single member into memory, without extraction.
import pf.OsStr
import pf.Path
import LocalFile

Archive :: [].{
	Entry : { path : Str, size : U64 }

	## The position of each entry is the index accepted by read!.
	entries! : Path => Try(List(Entry), _)
	entries! = |path| {
		source = LocalFile.resolve!(path)?
		bytes = LocalFile.run!("libs-archive", ["entries", source], 1_048_576)?
		text = Str.from_utf8(bytes) ? |_| InvalidListing
		parse(text)
	}

	## Empty files return an empty byte list. Invalid indices return an error.
	read! : Path, U64 => Try(List(U8), _)
	read! = |path, index| {
		source = LocalFile.resolve!(path)?
		LocalFile.run!("libs-archive", ["read", source, OsStr.from_str(index.to_str())], member_limit)
	}
}

member_limit : U64
member_limit = 67_108_864

parse : Str -> Try(List(Archive.Entry), [InvalidListing])
parse = |text| {
	if text == "" {
		return Ok([])
	}
	if !text.ends_with("\n") {
		return Err(InvalidListing)
	}
	text.drop_suffix("\n").split_on("\n").map_try(entry)
}

entry : Str -> Try(Archive.Entry, [InvalidListing])
entry = |line| {
	{ before, after: path } = line.split_first("\t") ? |_| InvalidListing
	size = U64.from_str(before) ? |_| InvalidListing
	if size > member_limit or path == "" or path.contains("\t") or path.contains("\r") {
		return Err(InvalidListing)
	}
	Ok({ path, size })
}

expect parse("0\tempty\n5\tdir/file one.txt\n") == Ok([{ path: "empty", size: 0 }, { path: "dir/file one.txt", size: 5 }])
expect parse("") == Ok([])
expect ["67\tname", "a.txt\n", "0\t\n", "1\ta\tb\n", "67108865\tx\n"].all(|text| parse(text).is_err())
