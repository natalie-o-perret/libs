## Split valid UTF-8 into scalars without assuming their terminal column widths.
Text :: [].{
	chars : Str -> List(Str)
	chars = |text| {
		out = Str.to_utf8(text).fold(
			{ parts: [], current: [] },
			|state, byte| {
				if byte < 128 or byte >= 192 {
					parts = if (state.current.is_empty()) state.parts else state.parts.append(Str.from_utf8_lossy(state.current))
					{ parts, current: [byte] }
				} else { ..state, current: state.current.append(byte) }
			},
		)
		if (out.current.is_empty()) out.parts else out.parts.append(Str.from_utf8_lossy(out.current))
	}
	# shortcut: only ASCII and narrow box-drawing glyphs, add Unicode width tables before rendering wide or combining glyphs.
	cells : Str -> List(Str)
	cells = |text| chars(text).map(
		|char| {
			bytes = Str.to_utf8(char)
			ascii = bytes.len() == 1 and bytes.first().ok_or(0) >= 32 and bytes.first().ok_or(0) <= 126
			if (ascii or "─│┌┐└┘├┤┬┴┼".contains(char)) char else "?"
		},
	)

	## Stop at the visible prefix for printable ASCII. If a control byte or
	## multibyte character occurs, use the same scalar rules as styled text.
	clip : Str, U64 -> { text : Str, width : U64 }
	clip = |text, limit| {
		prefix = text.to_utf8().take_first(limit)
		if prefix.all(|ch| ch >= 32 and ch <= 126) {
			return { text: Str.from_utf8_lossy(prefix), width: prefix.len() }
		}
		visible = cells(text).take_first(limit)
		{ text: Str.join_with(visible, ""), width: visible.len() }
	}
}

expect Text.chars("aé🙂") == ["a", "é", "🙂"]
expect Text.chars("") == []
expect Str.join_with(Text.cells("é🙂e\u(0301)\u(001b)[31m\n\u(009b)"), "") == "??e??[31m??"
expect Text.cells("┌─┬┐│├┼┤└┴┘") == ["┌", "─", "┬", "┐", "│", "├", "┼", "┤", "└", "┴", "┘"]

expect Text.clip("hello", 3) == { text: "hel", width: 3 }
expect Text.clip("ab└c", 3) == { text: "ab└", width: 3 }
expect Text.clip("a\u(001b)z", 2) == { text: "a?", width: 2 }
expect Text.clip("hello", 0) == { text: "", width: 0 }
