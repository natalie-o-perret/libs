package client

import (
	"github.com/natalie-o-perret/libs/go/protocols/sftp/sftp"
	"testing"
)

func TestNamesPayload(t *testing.T) {
	header := sftp.AppendUint32(nil, 7)
	payload := sftp.AppendUint32(header, 1)
	payload = sftp.AppendString(payload, "one.txt")
	payload = sftp.AppendString(payload, "long display")
	payload = sftp.AppendUint32(payload, 0)
	entries, err := decodeNames(sftp.Packet{Type: sftp.TypeName, Payload: payload}, nil)
	if err != nil || len(entries) != 1 || entries[0].Name != "one.txt" {
		t.Fatalf("entries=%v err=%v", entries, err)
	}
	for _, packet := range []sftp.Packet{
		{Type: sftp.TypeData, Payload: payload},
		{Type: sftp.TypeName, Payload: payload[:6]},
		{Type: sftp.TypeName, Payload: payload[:len(payload)-1]},
		{Type: sftp.TypeName, Payload: append(payload, 0)},
		{Type: sftp.TypeName, Payload: sftp.AppendUint32(nil, 7)},
		{Type: sftp.TypeName, Payload: sftp.AppendUint32(sftp.AppendUint32(nil, 7), 0)},
		{Type: sftp.TypeName, Payload: sftp.AppendUint32(sftp.AppendUint32(nil, 7), 1<<31)},
	} {
		if _, err := decodeNames(packet, nil); err == nil {
			t.Errorf("accepted invalid packet %v", packet)
		}
	}
}
