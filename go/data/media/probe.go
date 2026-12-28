package media

import (
	"encoding/json"
	"errors"
	"strings"
)

func parseInfo(data []byte) (Info, error) {
	var probe struct {
		Streams []struct {
			Type                    string `json:"codec_type"`
			Codec                   string `json:"codec_name"`
			Rate                    int    `json:"sample_rate,string"`
			Channels, Width, Height int
			Disposition             struct {
				Cover int `json:"attached_pic"`
			}
		}
		Format struct {
			Name string `json:"format_name"`
		}
	}
	if err := json.Unmarshal(data, &probe); err != nil {
		return Info{}, err
	}
	var info Info
	for _, s := range probe.Streams {
		switch {
		case s.Type == "video" && s.Disposition.Cover == 0 && info.VideoCodec == "":
			if s.Codec == "" || s.Width <= 0 || s.Height <= 0 {
				return Info{}, errors.New("invalid video stream")
			}
			info.VideoCodec, info.Width, info.Height = s.Codec, s.Width, s.Height
		case s.Type == "audio" && info.AudioCodec == "":
			if s.Codec == "" || s.Rate <= 0 || s.Channels <= 0 {
				return Info{}, errors.New("invalid audio stream")
			}
			info.AudioCodec, info.SampleRate, info.Channels = s.Codec, s.Rate, s.Channels
		}
	}
	switch {
	case probe.Format.Name == "" || (info.VideoCodec == "" && info.AudioCodec == ""):
		return Info{}, errors.New("missing media format or stream")
	case info.VideoCodec == "":
		info.Kind = "audio"
	case strings.HasSuffix(probe.Format.Name, "_pipe"):
		info.Kind = "image"
	default:
		info.Kind = "video"
	}
	return info, nil
}
