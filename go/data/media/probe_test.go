package media

import "testing"

func TestProbe(t *testing.T) {
	for _, data := range []string{
		"invalid", "{}", `{"format":{"format_name":"ogg"}}`,
		`{"streams":[{"codec_type":"video","height":2}]}`,
		`{"streams":[{"codec_type":"audio","channels":0}]}`,
	} {
		if _, err := parseInfo([]byte(data)); err == nil {
			t.Errorf("accepted %s", data)
		}
	}
	for kind, data := range map[string]string{
		"image": `{"format":{"format_name":"png_pipe"},"streams":[
			{"codec_type":"video","codec_name":"png","width":1,"height":1}]}`,
		"audio": `{"format":{"format_name":"mp3"},"streams":[
			{"codec_type":"audio","codec_name":"mp3","sample_rate":"8000","channels":1}]}`,
	} {
		if info, err := parseInfo([]byte(data)); err != nil || info.Kind != kind {
			t.Errorf("expected %s, got %+v and %v", kind, info, err)
		}
	}
}
