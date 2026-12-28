package media

import (
	"context"
	"errors"
)

func (f *File) decode(ctx context.Context, x, y, stride int, options ...string) ([]byte, error) {
	if x <= 0 || y <= 0 {
		return nil, errors.New("missing requested stream")
	}
	if x > 128*mib/stride/y {
		return nil, errors.New("decoded media exceeds 128 MiB")
	}
	args := []string{"-hide_banner", "-nostdin", "-xerror", "-noautorotate"}
	args = append(args, input(f.path)...)
	args = append(args, "-threads", "1")
	args = append(args, options...)
	return capture(ctx, x*y*stride, "ffmpeg", append(args, "pipe:1")...)
}

// Frame returns the first non-cover frame in coded orientation, as packed RGB24.
func (f *File) Frame(ctx context.Context) ([]byte, error) {
	b, err := f.decode(ctx, f.info.Width, f.info.Height, 3,
		"-map", "0:V:0", "-frames:v", "1", "-pix_fmt", "rgb24", "-f", "rawvideo")
	if err == nil && len(b) != 3*f.info.Width*f.info.Height {
		return nil, errors.New("incomplete frame")
	}
	return b, err
}

// Audio returns up to one second of interleaved signed 16-bit little-endian
// PCM at the source rate and channel count.
func (f *File) Audio(ctx context.Context) ([]byte, error) {
	b, err := f.decode(ctx, f.info.SampleRate, f.info.Channels, 2,
		"-map", "0:a:0", "-t", "1", "-c:a", "pcm_s16le", "-f", "s16le")
	if err == nil && (len(b) == 0 || len(b)%(2*f.info.Channels) != 0) {
		return nil, errors.New("empty or incomplete audio")
	}
	return b, err
}
