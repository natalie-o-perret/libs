import gleam/dynamic/decode
import gleam_sql/scan

@external(erlang, "bench_runner", "run")
pub fn main() -> Nil

pub fn row() -> decode.Decoder(#(Int, String)) {
  use id <- scan.column("id", decode.int)
  use label <- scan.column("label", decode.string)
  decode.success(#(id, label))
}
