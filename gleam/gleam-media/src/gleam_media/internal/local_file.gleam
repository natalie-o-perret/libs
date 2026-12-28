import gleam_media/error.{type Error}

/// Validate the local file and turn option-like names into absolute paths.
@external(erlang, "gleam_media_ffi", "local_file")
pub fn resolve(path: String) -> Result(String, Error)

/// Spawn an executable with separate arguments and bounded binary output.
@external(erlang, "gleam_media_ffi", "run")
pub fn run(
  program: String,
  args: List(String),
  limit: Int,
) -> Result(BitArray, Error)
