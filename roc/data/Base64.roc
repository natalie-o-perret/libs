## Base64 (RFC 4648), the standard alphabet with `=` padding.
Base64 :: [].{

	## One pass over the bytes: every 3 bytes, the 24 bits become 4 characters.
	encode : List(U8) -> Str
	encode = |bytes| {
		var $out = List.reserve([], (bytes.len() + 2) // 3 * 4)
		var $at = 0.U64
		while $at + 3 <= bytes.len() {
			first = bytes.get($at).ok_or(0).to_u32().shl_wrap(16)
			second = bytes.get($at + 1).ok_or(0).to_u32().shl_wrap(8)
			third = bytes.get($at + 2).ok_or(0).to_u32()
			$out = push_symbols($out, first.bitwise_or(second).bitwise_or(third), 4)
			$at = $at + 3
		}
		tail = bytes.drop_first($at)
		Str.from_utf8_lossy(
			match tail {
				[a] => push_symbols($out, a.to_u32().shl_wrap(16), 2).concat(['=', '='])
				[a, b] => push_symbols($out, a.to_u32().shl_wrap(16).bitwise_or(b.to_u32().shl_wrap(8)), 3).append('=')
				_ => $out
			},
		)
	}

	## Strict: the length must be a multiple of 4, `=` only at the very end.
	## `InvalidBase64(offset)` points at the 1st 4-character group that's wrong.
	decode : Str -> Try(List(U8), [InvalidBase64(U64)])
	decode = |text| {
		bytes = Str.to_utf8(text)
		padding = match (bytes.len() % 4, bytes.take_last(2)) {
			(0, ['=', '=']) => Ok(2)
			(0, [_, '=']) => Ok(1)
			(0, _) => Ok(0)
			_ => Err(InvalidBase64(bytes.len() // 4 * 4))
		}?
		start = { group: 0, count: 0, position: 0, out: List.reserve([], bytes.len() // 4 * 3) }
		final = bytes.drop_last(padding).fold_try(start, decode_step)?
		Ok(
			match padding {
				2 => push_bytes(final.out, final.group.shr_zf_wrap(4), 1)
				1 => push_bytes(final.out, final.group.shr_zf_wrap(2), 2)
				_ => final.out
			},
		)
	}
}

## Every 4 characters, the 24 bits become 3 bytes.
decode_step : { group : U32, count : U8, position : U64, out : List(U8) }, U8 -> Try({ group : U32, count : U8, position : U64, out : List(U8) }, [InvalidBase64(U64)])
decode_step = |state, char| {
	value = value_of(char).map_err(|_| InvalidBase64(state.position // 4 * 4))?
	group = state.group.shl_wrap(6).bitwise_or(value)
	position = state.position + 1
	match state.count {
		3 => Ok({ group: 0, count: 0, position, out: push_bytes(state.out, group, 3) })
		_ => Ok({ group, count: state.count + 1, position, out: state.out })
	}
}

alphabet : List(U8)
alphabet = Str.to_utf8("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/")

## The top `count` characters of a 24-bit group.
push_symbols : List(U8), U32, U64 -> List(U8)
push_symbols = |out, group, count| {
	pair = out.append(symbol(group.shr_zf_wrap(18))).append(symbol(group.shr_zf_wrap(12)))
	if count == 2 {
		return pair
	}
	triple = pair.append(symbol(group.shr_zf_wrap(6)))
	if (count == 3) triple else triple.append(symbol(group))
}

symbol : U32 -> U8
symbol = |value| alphabet.get(value.bitwise_and(63).to_u64()).ok_or('=')

## The low `count` bytes of a group, high byte first.
push_bytes : List(U8), U32, U64 -> List(U8)
push_bytes = |out, group, count| [16, 8, 0].drop_first(3 - count).fold(out, |acc, shift| acc.append(group.shr_zf_wrap(shift).to_u8_wrap()))

value_of : U8 -> Try(U32, [Invalid])
value_of = |char| match char {
	_ if char >= 'A' and char <= 'Z' => Ok((char - 'A').to_u32())
	_ if char >= 'a' and char <= 'z' => Ok((char - 'a' + 26).to_u32())
	_ if char >= '0' and char <= '9' => Ok((char - '0' + 52).to_u32())
	'+' => Ok(62)
	'/' => Ok(63)
	_ => Err(Invalid)
}

expect ["", "f", "fo", "foo", "foob", "fooba", "foobar"].map(|text| Base64.encode(Str.to_utf8(text))) == ["", "Zg==", "Zm8=", "Zm9v", "Zm9vYg==", "Zm9vYmE=", "Zm9vYmFy"]
expect ["", "Zg==", "Zm8=", "Zm9v", "Zm9vYmFy"].map(Base64.decode) == ["", "f", "fo", "foo", "foobar"].map(|text| Ok(Str.to_utf8(text)))
expect Base64.decode(Base64.encode([0, 0xFF, 0x10, 0x80, 0x7F])) == Ok([0, 0xFF, 0x10, 0x80, 0x7F])
expect [Base64.decode("Zg="), Base64.decode("Zg==Zg=="), Base64.decode("Zm9v!A==")] == [Err(InvalidBase64(0)), Err(InvalidBase64(0)), Err(InvalidBase64(4))]
expect [254, 255, 256].all(|n| Base64.decode(Base64.encode(List.repeat(255, n))) == Ok(List.repeat(255, n)))
