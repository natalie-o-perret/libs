## Reserve a USER prefix so ordinary IRC clients retain full replay on attach.
import pf.Env

Device :: [].{
	user! : {} => Try(Str, _)
	user! = |_| match Env.var!("IRC_DEVICE_ID") {
		Err(VarNotFound(_)) => Ok("roc")
		Err(err) => Err(err)
		Ok(raw) => {
			id = raw.to_str_try() ? |_| InvalidDevice
			if (valid(id)) Ok("device-${id}") else Err(InvalidDevice)
		}
	}

	valid : Str -> Bool
	valid = |id| {
		id != "" and id.count_utf8_bytes() <= 32 and id.to_utf8().all(
			|byte| (byte >= 'a' and byte <= 'z') or (byte >= 'A' and byte <= 'Z')
				or (byte >= '0' and byte <= '9') or byte == '_' or byte == '-',
		)
	}
}

expect Device.valid("phone-2_A")
expect Device.valid(Str.repeat("a", 32))
expect !Device.valid(Str.repeat("a", 33))
expect !Device.valid("")
expect !Device.valid("bad\nname")
expect !Device.valid("á")
