import gleam/bit_array
import gleam/list
import gleam_media as media
import gleam_media/archive
import gleam_media/error
import gleam_media/internal/local_file
import gleam_media/internal/probe
import gleam_media_cli
import gleeunit

pub fn main() {
  gleeunit.main()
}

fn tracks(streams: String) {
  bit_array.from_string(
    "{\"format\":{\"format_name\":\"mov,mp4\"},\"streams\":[" <> streams <> "]}",
  )
  |> probe.parse
}

pub fn select_streams_test() {
  let assert Ok(selection) =
    tracks(
      "{\"index\":1,\"codec_type\":\"video\",\"disposition\":{\"attached_pic\":1}},
     {\"index\":2,\"codec_type\":\"subtitle\"},
     {\"index\":3,\"codec_type\":\"audio\",\"codec_name\":\"aac\",\"sample_rate\":\"48000\",\"channels\":2},
     {\"index\":4,\"codec_type\":\"video\",\"codec_name\":\"h264\",\"width\":32,\"height\":16},
     {\"index\":5,\"codec_type\":\"video\"},
     {\"index\":6,\"codec_type\":\"audio\"}",
    )
  assert selection.format == "mov,mp4"
  assert selection.video
    == probe.Stream(4, "video", "h264", 32, 16, 0, 0, False)
  assert selection.audio
    == probe.Stream(3, "audio", "aac", 0, 0, 48_000, 2, False)
}

pub fn ignore_cover_art_test() {
  let assert Ok(selection) =
    tracks(
      "{\"index\":0,\"codec_type\":\"video\",\"disposition\":{\"attached_pic\":1}},
     {\"index\":1,\"codec_type\":\"audio\",\"codec_name\":\"mp3\",\"sample_rate\":\"44100\",\"channels\":1}",
    )
  assert selection.video.index == -1
  assert selection.video.width == 0
  assert selection.video.codec == ""
  assert selection.audio.index == 1
}

pub fn reject_incomplete_metadata_test() {
  assert probe.parse(<<0, 255>>) == Error(error.InvalidMedia)
  list.each(
    [
      "",
      "{\"index\":0,\"codec_type\":\"subtitle\"}",
      "{\"index\":1,\"codec_type\":\"video\",\"disposition\":{\"attached_pic\":1}}",
      "{\"index\":0,\"codec_type\":\"video\",\"codec_name\":\"png\",\"height\":10}",
      "{\"index\":0,\"codec_type\":\"audio\",\"codec_name\":\"mp3\",\"sample_rate\":\"bad\",\"channels\":1}",
    ],
    fn(input) {
      assert tracks(input) == Error(error.InvalidMedia)
    },
  )
}

pub fn archive_listing_test() {
  assert archive.parse(<<>>) == Ok([])
  assert archive.parse(bit_array.from_string(
      "0\tempty\n5\tdir/file one.txt\n1\té\n",
    ))
    == Ok([
      archive.Entry(0, "empty"),
      archive.Entry(5, "dir/file one.txt"),
      archive.Entry(1, "é"),
    ])
  assert archive.parse(<<255>>) == Error(error.InvalidListing)
  list.each(
    ["67\tname", "a.txt\n", "0\t\n", "1\ta\tb\n", "67108865\tx\n", "-1\tx\n"],
    fn(input) {
      assert archive.parse(bit_array.from_string(input))
        == Error(error.InvalidListing)
    },
  )
}

pub fn reject_non_files_test() {
  list.each(
    [".", "https://example.invalid/video.mp4", "file\u{0000}.png"],
    fn(path) {
      assert media.info(path) == Error(error.NotFile)
      assert media.frame(path) == Error(error.NotFile)
      assert media.audio(path) == Error(error.NotFile)
      assert archive.entries(path) == Error(error.NotFile)
      assert archive.read(path, 0) == Error(error.NotFile)
    },
  )
}

pub fn reject_invalid_commands_test() {
  assert gleam_media_cli.run(["audio"]) == Error(error.InvalidArguments)
  assert archive.read(".", -1) == Error(error.InvalidIndex)
  list.each(["-0", "-1", "+0", "1.5", "", "foo"], fn(text) {
    assert gleam_media_cli.run(["read", ".", text]) == Error(error.InvalidIndex)
  })
}

pub fn bounded_output_test() {
  let args = [
    "+S",
    "1:1",
    "-noshell",
    "-eval",
    "io:put_chars(\"ab\"), halt(0).",
  ]
  assert local_file.run("erl", args, 2) == Ok(<<97, 98>>)
  assert local_file.run("erl", args, 1) == Error(error.TooLarge)
}

pub fn missing_tool_test() {
  let tool = "gleam-media-no-such-tool"
  assert local_file.run(tool, [], 4096) == Error(error.MissingTool(tool))
}
