package main

import (
	"bufio"
	"bytes"
	"context"
	"crypto/rand"
	"crypto/sha1"
	"encoding/binary"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strconv"
	"time"

	ab "github.com/anacrolix/torrent/bencode"
	am "github.com/anacrolix/torrent/metainfo"
	pp "github.com/anacrolix/torrent/peer_protocol"
	"github.com/bits-and-blooms/bitset"
	torrent "github.com/natalie-o-perret/libs/go/protocols/torrent"
	"github.com/natalie-o-perret/libs/go/protocols/torrent/bencode"
	"github.com/natalie-o-perret/libs/go/protocols/torrent/bitfield"
	"github.com/natalie-o-perret/libs/go/protocols/torrent/metainfo"
	"github.com/natalie-o-perret/libs/go/protocols/torrent/peer"
	"github.com/natalie-o-perret/libs/go/protocols/torrent/piece"
	"github.com/natalie-o-perret/libs/go/protocols/torrent/tracker"
)

func torrentCases() {
	payload := bytes.Repeat([]byte("test"), piece.BlockSize/4)
	hash := sha1.Sum(payload)
	raw := must(ab.Marshal(map[string]any{"announce": "http://127.0.0.1/announce", "info": map[string]any{
		"length": int64(len(payload)), "name": "test.bin", "piece length": piece.BlockSize, "pieces": string(hash[:]),
	}}))
	compare("54", "Decode a nested bencoded dictionary", "anacrolix/bencode", func() any {
		return must(bencode.Decode(bytes.NewReader(raw)))
	}, func() any {
		var v any
		check(ab.Unmarshal(raw, &v))
		return v
	})
	const n = 32768
	left, right := bitfield.New(n), bitset.New(n)
	for i := 0; i < n; i += 3 {
		left.Set(i)
		right.Set(uint(i))
	}
	compare("55", "Count set bits in 32768 piece positions", "bits-and-blooms/bitset", left.Count, func() int { return int(right.Count()) })
	type info struct {
		name, announce string
		length, size   int64
		pieces         int
		digest         [20]byte
	}
	compare("56", "Decode single-file v1 metainfo and hash info", "anacrolix/metainfo", func() info {
		m := must(metainfo.Decode(bytes.NewReader(raw)))
		return info{m.Info.Name, m.Announce, m.Info.Length, m.Info.PieceLength, m.Info.PieceCount(), m.InfoHash}
	}, func() info {
		m := must(am.Load(bytes.NewReader(raw)))
		i := must(m.UnmarshalInfo())
		return info{i.Name, m.Announce, i.Length, i.PieceLength, i.NumPieces(), m.HashInfoBytes()}
	})
	if enabled("57") {
		server := announceServer(6881)
		defer server.Close()
		request := tracker.AnnounceRequest{Event: tracker.EventStarted, InfoHash: hash, PeerID: [20]byte{'g', 'o'}, Port: 6881, Left: int64(len(payload)), NumWant: 50}
		compare("57", "HTTP announce and decode one compact peer", "net/http + anacrolix/bencode", func() announceResult {
			r := must(tracker.Announce(server.URL, request))
			return announceResult{r.Interval, r.Peers[0].String()}
		}, func() announceResult { return nativeAnnounce(server.URL, request) })
	}
	compare("58", "Encode a length-prefixed block request", "anacrolix/peer_protocol", func() []byte {
		var b bytes.Buffer
		check(peer.WriteMessage(&b, &peer.Message{ID: peer.MsgRequest, Payload: peer.FormatRequest(5, 16384, 16384)}))
		return b.Bytes()
	}, func() []byte {
		return must(pp.Message{Type: pp.Request, Index: 5, Begin: 16384, Length: 16384}.MarshalBinary())
	})
	data := bytes.Repeat([]byte("abcdefghijklmnop"), 4096)
	digest := sha1.Sum(data)
	order := []int{2, 0, 3, 1}
	compare("59", "Assemble four reordered 16 KiB blocks and verify", "Go copy + crypto/sha1", func() []byte {
		s := piece.New(0, digest, len(data))
		for _, i := range order {
			check(s.Store(i*piece.BlockSize, data[i*piece.BlockSize:(i+1)*piece.BlockSize]))
		}
		if !s.Complete() {
			panic("incomplete piece")
		}
		check(s.Verify())
		return s.Data()
	}, func() []byte {
		buf := make([]byte, len(data))
		var have [4]bool
		for _, i := range order {
			copy(buf[i*piece.BlockSize:], data[i*piece.BlockSize:(i+1)*piece.BlockSize])
			have[i] = true
		}
		if have != [4]bool{true, true, true, true} || sha1.Sum(buf) != digest {
			panic("bad piece")
		}
		return buf
	})
	if enabled("60") {
		download(must(metainfo.Decode(bytes.NewReader(raw))), payload)
	}
}

type announceResult struct {
	interval int
	addr     string
}

// Single-peer, compact IPv4 tracker shared by both implementations.
func announceServer(port int) *httptest.Server {
	peer := []byte{127, 0, 0, 1, byte(port >> 8), byte(port)}
	body := must(ab.Marshal(map[string]any{"interval": 60, "peers": string(peer)}))
	return httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		q := r.URL.Query()
		if len(q.Get("info_hash")) != 20 || len(q.Get("peer_id")) != 20 || q.Get("compact") != "1" || q.Get("event") == "" {
			http.Error(w, "invalid announce", 400)
			return
		}
		_, _ = w.Write(body)
	}))
}

func nativeAnnounce(address string, req tracker.AnnounceRequest) announceResult {
	u := must(url.Parse(address))
	q := url.Values{"info_hash": {string(req.InfoHash[:])}, "peer_id": {string(req.PeerID[:])},
		"compact": {"1"}, "port": {strconv.Itoa(int(req.Port))}, "uploaded": {strconv.FormatInt(req.Uploaded, 10)},
		"downloaded": {strconv.FormatInt(req.Downloaded, 10)}, "left": {strconv.FormatInt(req.Left, 10)},
		"numwant": {strconv.Itoa(req.NumWant)}, "event": {string(req.Event)}}
	u.RawQuery = q.Encode()
	client := http.Client{Timeout: 30 * time.Second}
	response := must(client.Get(u.String()))
	defer response.Body.Close()
	if response.StatusCode != 200 {
		panic(response.Status)
	}
	var v struct {
		Interval int    `bencode:"interval"`
		Peers    string `bencode:"peers"`
	}
	check(ab.Unmarshal(must(io.ReadAll(io.LimitReader(response.Body, 4<<20))), &v))
	peer := []byte(v.Peers)
	if len(peer) != 6 {
		panic("wrong compact peer length")
	}
	return announceResult{v.Interval, net.JoinHostPort(net.IP(peer[:4]).String(), strconv.Itoa(int(binary.BigEndian.Uint16(peer[4:]))))}
}

type bufferAt []byte

func (buf bufferAt) WriteAt(p []byte, off int64) (int, error) {
	n := copy(buf[off:], p)
	if n != len(p) {
		return n, io.ErrShortWrite
	}
	return n, nil
}

func download(m *metainfo.MetaInfo, data []byte) {
	peers := loopback()
	defer peers.Close()
	srv := announceServer(peers.Addr().(*net.TCPAddr).Port)
	defer srv.Close()
	m.Announce = srv.URL
	go func() {
		for {
			c, err := peers.Accept()
			if err != nil {
				return
			}
			seed(c, m.InfoHash, data)
		}
	}()
	compare("60", "Announce twice, download and verify 16 KiB locally", "Go + anacrolix single peer", func() []byte {
		out := make(bufferAt, len(data))
		check(torrent.Download(context.Background(), m, out))
		return out
	}, func() []byte { return downloadOne(m) })
}

// A single known piece is available. Both clients must exchange a valid
// handshake and request it from the advertised peer to obtain the bytes.
func seed(c net.Conn, hash metainfo.Hash, data []byte) {
	defer c.Close()
	check(c.SetDeadline(time.Now().Add(5 * time.Second)))
	must(peer.Handshake(c, hash, [20]byte{'s', 'e', 'e', 'd'}))
	if must(peer.ReadMessage(c)).ID != peer.MsgInterested {
		panic("expected interested")
	}
	check(peer.WriteMessage(c, &peer.Message{ID: peer.MsgBitfield, Payload: []byte{128}}))
	check(peer.WriteMessage(c, &peer.Message{ID: peer.MsgUnchoke}))
	r := must(peer.ReadMessage(c))
	if r.ID != peer.MsgRequest || !bytes.Equal(r.Payload, peer.FormatRequest(0, 0, uint32(len(data)))) {
		panic("bad block request")
	}
	check(peer.WriteMessage(c, &peer.Message{ID: peer.MsgPiece, Payload: append(make([]byte, 8), data...)}))
}

// Minimal single-peer downloader built on anacrolix's public codec. It
// supports the successful one-piece exchange only, with no scheduler.
func downloadOne(m *metainfo.MetaInfo) []byte {
	var id [20]byte
	must(rand.Read(id[:]))
	req := tracker.AnnounceRequest{Event: tracker.EventStarted, InfoHash: m.InfoHash, PeerID: id, Port: 6881, Left: m.Info.Length, NumWant: 50}
	c := dial(nativeAnnounce(m.Announce, req).addr)
	defer c.Close()
	hash := am.Hash(m.InfoHash)
	if must(pp.Handshake(context.Background(), c, &hash, id, pp.PeerExtensionBits{})).Hash != hash {
		panic("bad info hash")
	}
	d := pp.Decoder{R: bufio.NewReader(c), MaxLength: 1 << 20}
	send := func(msg pp.Message) { must(c.Write(must(msg.MarshalBinary()))) }
	receive := func(kind pp.MessageType) pp.Message {
		var msg pp.Message
		check(d.Decode(&msg))
		if msg.Type != kind {
			panic("unexpected peer frame")
		}
		return msg
	}
	send(pp.Message{Type: pp.Interested})
	if !receive(pp.Bitfield).Bitfield[0] {
		panic("piece missing")
	}
	receive(pp.Unchoke)
	send(pp.Message{Type: pp.Request, Length: pp.Integer(m.Info.Length)})
	block := receive(pp.Piece)
	if block.Index != 0 || block.Begin != 0 || sha1.Sum(block.Piece) != m.Info.Pieces[0] {
		panic("bad block")
	}
	out := make(bufferAt, m.Info.Length)
	must(out.WriteAt(block.Piece, 0))
	req.Event = tracker.EventCompleted
	req.Downloaded, req.Left, req.NumWant = m.Info.Length, 0, 0
	nativeAnnounce(m.Announce, req)
	return out
}
