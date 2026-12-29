import gleam/bit_array
import gleam/list
import gleam/result
import gleam/string
import gleam_torrent
import gleam_torrent/bencode.{Bytes, Dictionary, Integer, Items}
import gleam_torrent/bitfield
import gleam_torrent/metainfo
import gleam_torrent/peer
import gleam_torrent/piece
import gleam_torrent/tracker
import gleeunit
import gleeunit/should

pub fn main() {
  gleeunit.main()
}

pub fn bencode_roundtrip_test() {
  let value =
    Dictionary([#(<<"a":utf8>>, Items([Integer(-42), Bytes(<<0, 255>>)]))])
  bencode.encode(value)
  |> result.try(bencode.decode)
  |> should.equal(Ok(value))
}

pub fn bencode_rejection_test() {
  [
    "i-0e",
    "i01e",
    "i+1e",
    "i9223372036854775808e",
    "01:a",
    "4:abc",
    "d1:bi1e1:ai2ee",
    "d1:ai1e1:ai2ee",
    "i1ejunk",
    "lejunk",
  ]
  |> gleam_list_errors
}

fn gleam_list_errors(inputs: List(String)) {
  case inputs {
    [] -> Nil
    [input, ..rest] -> {
      bencode.decode(bit_array.from_string(input))
      |> result.is_error
      |> should.be_true
      gleam_list_errors(rest)
    }
  }
}

pub fn canonical_decimal_limits_test() {
  bencode.decode(<<"i-9223372036854775808e":utf8>>)
  |> should.equal(Ok(Integer(-9_223_372_036_854_775_808)))
  bencode.decode(<<"i9223372036854775807e":utf8>>)
  |> should.equal(Ok(Integer(9_223_372_036_854_775_807)))
  bencode.decode(<<"li0e0:e":utf8>>)
  |> should.equal(Ok(Items([Integer(0), Bytes(<<>>)])))
  gleam_list_errors([
    "i-9223372036854775809e",
    "i-01e",
    "i1xe",
    "i-e",
    "ie",
    "1a:a",
    "d:i1ee",
  ])
  bencode.decode(<<105, 255, 101>>) |> should.be_error
}

pub fn bitfield_size_and_padding_test() {
  bitfield.new(0) |> should.equal(Ok(<<>>))
  bitfield.new(9) |> should.equal(Ok(<<0, 0>>))
  bitfield.new(-1) |> should.be_error
  bitfield.new(134_217_729) |> should.be_error
  bitfield.validate(<<>>, 0) |> should.equal(Ok(Nil))
  bitfield.validate(<<>>, -1) |> should.be_error
  bitfield.validate(<<>>, 134_217_728)
  |> should.equal(Error("wrong bitfield length"))
  bitfield.validate(<<>>, 134_217_729)
  |> should.equal(Error("invalid bitfield size"))
  bitfield.validate(<<255>>, 8) |> should.equal(Ok(Nil))
  bitfield.validate(<<254>>, 7) |> should.equal(Ok(Nil))
  bitfield.validate(<<255>>, 7) |> should.be_error
  bitfield.validate(<<255, 128>>, 9) |> should.equal(Ok(Nil))
  bitfield.validate(<<255, 129>>, 9) |> should.be_error
  bitfield.validate(<<255, 0>>, 8) |> should.be_error
}

pub fn peer_test() {
  let hash = piece.sha1(<<"test":utf8>>)
  let assert Ok(handshake) = peer.handshake(hash, hash)
  peer.parse_handshake(handshake, hash) |> should.equal(Ok(#(hash, <<>>)))
  let message = peer.Request(2, 16_384, 42)
  peer.encode(message)
  |> result.try(peer.decode)
  |> should.equal(Ok(#(message, <<>>)))
  peer.encode(peer.Have(-1)) |> result.is_error |> should.be_true
  peer.decode(<<2:32, 0, 1>>) |> result.is_error |> should.be_true
  peer.decode(<<2_000_000:32>>) |> result.is_error |> should.be_true
}

pub fn byte_alignment_test() {
  let partial_hash = <<0:size(159)>>
  let hash = piece.sha1(<<>>)
  bencode.encode(Bytes(<<1:size(1)>>)) |> should.be_error
  bencode.encode(Dictionary([#(<<1:size(1)>>, Integer(0))]))
  |> should.be_error
  peer.handshake(partial_hash, hash) |> should.be_error
  peer.handshake(hash, partial_hash) |> should.be_error
  peer.encode(peer.Bitfield(<<1:size(1)>>)) |> should.be_error
  piece.new(0, partial_hash, 1) |> should.be_error
  let assert Ok(state) = piece.new(0, hash, 1)
  piece.store(state, 0, <<1:size(1)>>) |> should.be_error
  bitfield.validate(<<0:size(7)>>, 7) |> should.be_error
  tracker.query(tracker.Announce(
    partial_hash,
    hash,
    6881,
    0,
    0,
    0,
    0,
    tracker.Regular,
  ))
  |> should.be_error
  tracker.query(tracker.Announce(
    hash,
    partial_hash,
    6881,
    0,
    0,
    0,
    0,
    tracker.Regular,
  ))
  |> should.be_error
}

pub fn bitfield_test() {
  let assert Ok(field) = bitfield.new(9)
  let assert Ok(field) = bitfield.set(field, 8, True)
  bitfield.has(field, 8) |> should.be_true
  bitfield.count(field) |> should.equal(1)
  bitfield.validate(field, 9) |> should.equal(Ok(Nil))
  bitfield.validate(<<0, 1>>, 9) |> result.is_error |> should.be_true
  bitfield.set(field, -1, True) |> result.is_error |> should.be_true
}

pub fn piece_test() {
  let bytes = <<"abc":utf8>>
  let assert Ok(state) = piece.new(0, piece.sha1(bytes), 3)
  let assert Ok(state) = piece.store(state, 0, bytes)
  let assert Ok(state) = piece.store(state, 0, bytes)
  piece.complete(state) |> should.be_true
  piece.data(state) |> should.equal(Ok(bytes))
  piece.store(state, 0, <<"bad":utf8>>) |> result.is_error |> should.be_true
  piece.store(state, -1, bytes) |> result.is_error |> should.be_true
}

pub fn metainfo_and_cli_test() {
  let assert Ok(data) =
    bencode.encode(
      Dictionary([
        #(<<"announce":utf8>>, Bytes(<<"http://localhost/announce":utf8>>)),
        #(
          <<"info":utf8>>,
          Dictionary([
            #(<<"length":utf8>>, Integer(3)),
            #(<<"name":utf8>>, Bytes(<<"test.txt":utf8>>)),
            #(<<"piece length":utf8>>, Integer(16_384)),
            #(<<"pieces":utf8>>, Bytes(piece.sha1(<<"abc":utf8>>))),
          ]),
        ),
      ]),
    )
  let assert Ok(meta) = metainfo.decode(data)
  meta.name |> should.equal("test.txt")
  metainfo.total_length(meta) |> should.equal(3)
  gleam_torrent.info(data)
  |> should.equal(Ok(
    "Name:         test.txt\nInfoHash:     "
    <> gleam_torrent.hex(meta.info_hash)
    <> "\nPieceLength:  16384\nPieces:       1\nTotalLength:  3"
    <> "\nAnnounce:     http://localhost/announce"
    <> "\nTrackers:\n  http://localhost/announce",
  ))
}

pub fn multifile_cli_test() {
  let assert Ok(data) =
    bencode.encode(
      Dictionary([
        #(<<"comment":utf8>>, Bytes(<<"test comment":utf8>>)),
        #(<<"created by":utf8>>, Bytes(<<"test creator":utf8>>)),
        #(
          <<"info":utf8>>,
          Dictionary([
            #(
              <<"files":utf8>>,
              Items([
                Dictionary([
                  #(<<"length":utf8>>, Integer(3)),
                  #(
                    <<"path":utf8>>,
                    Items([Bytes(<<"sub":utf8>>), Bytes(<<"file.txt":utf8>>)]),
                  ),
                ]),
              ]),
            ),
            #(<<"name":utf8>>, Bytes(<<"root":utf8>>)),
            #(<<"piece length":utf8>>, Integer(16_384)),
            #(<<"pieces":utf8>>, Bytes(piece.sha1(<<"abc":utf8>>))),
          ]),
        ),
      ]),
    )
  let assert Ok(meta) = metainfo.decode(data)
  gleam_torrent.info(data)
  |> should.equal(Ok(
    "Name:         root\nInfoHash:     "
    <> gleam_torrent.hex(meta.info_hash)
    <> "\nPieceLength:  16384\nPieces:       1\nTotalLength:  3"
    <> "\nComment:      test comment\nCreatedBy:    test creator"
    <> "\nFiles:\n  sub/file.txt  (3 bytes)",
  ))
}

pub fn tracker_tiers_test() {
  let tiers = [
    ["http://tracker-a", " http://tracker-b "],
    ["http://tracker-a", ""],
  ]
  let assert Ok(data) =
    bencode.encode(
      Dictionary([
        #(<<"announce":utf8>>, Bytes(<<" http://tracker-b ":utf8>>)),
        #(
          <<"announce-list":utf8>>,
          Items(
            list.map(tiers, fn(tier) {
              Items(
                list.map(tier, fn(url) { Bytes(bit_array.from_string(url)) }),
              )
            }),
          ),
        ),
        #(
          <<"info":utf8>>,
          Dictionary([
            #(<<"length":utf8>>, Integer(0)),
            #(<<"name":utf8>>, Bytes(<<"empty":utf8>>)),
            #(<<"piece length":utf8>>, Integer(16_384)),
            #(<<"pieces":utf8>>, Bytes(<<>>)),
          ]),
        ),
      ]),
    )
  let assert Ok(meta) = metainfo.decode(data)
  meta.announce |> should.equal(" http://tracker-b ")
  meta.announce_list |> should.equal(tiers)
  meta.trackers |> should.equal(["http://tracker-b", "http://tracker-a"])
}

pub fn tracker_test() {
  tracker.decode(<<"i1e":utf8>>) |> should.be_error
  tracker.decode(<<"le":utf8>>) |> should.be_error
  let assert Ok(data) =
    bencode.encode(
      Dictionary([
        #(<<"interval":utf8>>, Integer(60)),
        #(<<"peers":utf8>>, Bytes(<<127, 0, 0, 1, 6881:16>>)),
      ]),
    )
  let assert Ok(response) = tracker.decode(data)
  response.peers |> should.equal([tracker.Peer("127.0.0.1", 6881)])
  let assert Ok(query) =
    tracker.query(tracker.Announce(
      piece.sha1(<<>>),
      piece.sha1(<<>>),
      6881,
      0,
      0,
      3,
      10,
      tracker.Started,
    ))
  string.contains(query, "%DA%39") |> should.be_true
}

pub fn encoded_field_must_be_unique_and_fully_validated_test() {
  let assert Ok(#(_, raw)) =
    bencode.decode_with_field(<<"d1:xi3e1:y1:ze":utf8>>, "x")
  raw |> should.equal(<<"i3e":utf8>>)
  list.each(["de", "d1:xi3ee!", "d1:xi3e1:xi4ee", "d1:xi3e1:yi00ee"], fn(text) {
    bencode.decode_with_field(bit_array.from_string(text), "x")
    |> should.be_error
  })
}

pub fn peer_frame_boundaries_test() {
  peer.decode(<<10:32, 7, 42:32, 0:32, 9, 0:32>>)
  |> should.equal(Ok(#(peer.Piece(42, 0, <<9>>), <<0:32>>)))
  peer.decode(<<9:32, 7, 42:32, 0:32>>) |> should.be_error
  peer.decode(<<13:32, 6, 42:32, 0:32, 16_385:32>>) |> should.be_error
}

pub fn padding_diagnostics_test() {
  list.each([1, 2, 3, 4, 5, 6, 7], fn(pieces) {
    bitfield.validate(<<0>>, pieces) |> should.equal(Ok(Nil))
    bitfield.validate(<<1>>, pieces)
    |> should.equal(Error("nonzero padding bits"))
    bitfield.validate(<<0:size(pieces)>>, pieces)
    |> should.equal(Error("wrong bitfield length"))
  })
}

pub fn block_messages_and_same_length_payloads_test() {
  let cancel = peer.Cancel(3, 65_536, 16_384)
  let assert Ok(frame) = peer.encode(cancel)
  peer.decode(<<frame:bits, 0:32>>) |> should.equal(Ok(#(cancel, <<0:32>>)))
  peer.decode(<<13:32, 8, 3:32, 0:32, 0:32>>) |> should.be_error
  peer.decode(<<13:32, 7, 3:32, 0:32, 1, 2, 3, 4>>)
  |> should.equal(Ok(#(peer.Piece(3, 0, <<1, 2, 3, 4>>), <<>>)))
}

pub fn optional_tracker_fields_and_peer_order_test() {
  let addresses = <<0, 1, 10, 255, 1:16, 200, 201, 202, 203, 65_535:16>>
  let assert Ok(data) =
    bencode.encode(
      Dictionary([
        #(<<"complete":utf8>>, Integer(7)),
        #(<<"interval":utf8>>, Bytes(<<>>)),
        #(<<"peers":utf8>>, Bytes(addresses)),
        #(<<"tracker id":utf8>>, Bytes(<<"id":utf8>>)),
      ]),
    )
  tracker.decode(data)
  |> should.equal(
    Ok(
      tracker.Response(0, 0, 7, 0, "id", [
        tracker.Peer("0.1.10.255", 1),
        tracker.Peer("200.201.202.203", 65_535),
      ]),
    ),
  )
  tracker.decode(<<"d5:peers6:":utf8, 127, 0, 0, 1, 0:16, 101>>)
  |> should.be_error
  tracker.decode(<<"d5:peers1:xe":utf8>>) |> should.be_error
  tracker.decode(<<"d14:failure reason3:bad5:peers1:xe":utf8>>)
  |> should.equal(Error("bad"))
}
