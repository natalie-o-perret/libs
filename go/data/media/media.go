// Package media reads local images, audio, video and archives using FFmpeg
// and the repository's read-only libs-archive helper.
package media

import "context"

// Info describes the first non-cover video and first audio stream.
// Missing streams have empty codec names and zero dimensions or sample format.
type Info struct {
	Kind       string `json:"kind"` // image, audio or video
	VideoCodec string `json:"video_codec"`
	Width      int    `json:"width"`
	Height     int    `json:"height"`
	AudioCodec string `json:"audio_codec"`
	SampleRate int    `json:"sample_rate"`
	Channels   int    `json:"channels"`
}

// File stores metadata and a local path. Keep the file unchanged while in use.
type File struct {
	path string
	info Info
}

// Info returns the metadata captured by Open.
func (f *File) Info() Info { return f.info }

const formats = "png_pipe,jpeg_pipe,webp_pipe,wav,flac,mp3,ogg,mov,matroska,webm,avi"

func input(path string) []string {
	return []string{"-v", "error", "-threads", "1", "-protocol_whitelist", "file",
		"-format_whitelist", formats, "-i", path}
}

// Open probes the file's contents with ffprobe, independent of its extension.
func Open(ctx context.Context, path string) (*File, error) {
	file, err := localFile(path)
	if err != nil {
		return nil, err
	}
	args := []string{"-of", "json", "-show_entries",
		"stream=codec_name,codec_type,width,height,sample_rate,channels:" +
			"stream_disposition=attached_pic:format=format_name"}
	data, err := capture(ctx, mib, "ffprobe", append(args, input(file)...)...)
	if err != nil {
		return nil, err
	}
	info, err := parseInfo(data)
	if err != nil {
		return nil, err
	}
	return &File{path: file, info: info}, nil
}

// Preview runs the optional single-process backend for info, frame or audio.
// An empty successful result requests the standard FFmpeg filter path.
func Preview(ctx context.Context, operation, path string) ([]byte, error) {
	file, err := localFile(path)
	if err != nil {
		return nil, err
	}
	limit := 128 * mib
	if operation == "info" {
		limit = mib
	}
	return capture(ctx, limit, "libs-preview", operation, file)
}
