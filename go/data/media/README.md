# Media and archives

Import `github.com/natalie-o-perret/libs/go/data/media`. Install FFmpeg for
media and [build libs-archive](../../../docs/media.md) for compressed files.
Put the tools on PATH. The Go package uses the standard library.

[Ecosystem comparison](../../../docs/ecosystem/go.md#data) and
[ZIP results](../../../docs/ecosystem/measurements.md#reading-one-member-of-a-zip)

## Use

```go
import (
    "context"

    "github.com/natalie-o-perret/libs/go/data/media"
)

func firstFrame(ctx context.Context, path string) (media.Info, []byte, error) {
    file, err := media.Open(ctx, path)
    if err != nil {
        return media.Info{}, nil, err
    }
    pixels, err := file.Frame(ctx)
    return file.Info(), pixels, err
}
```

`Open` probes the file once. Keep the source unchanged until the last read.
`Frame` returns the first frame as packed RGB24 in coded orientation.
`Audio` returns up to a second of interleaved signed 16-bit little-endian
PCM at the original rate and channel count. Each command accepts a context
and has a 30-second timeout.

`media.Entries(ctx, path)` lists regular archive members in order. Pass
the zero-based ordinal to `media.Read(ctx, path, index)` to read one file
into memory. This also handles duplicate names and empty files.

## Try it from go/data

```sh
go run ./media/cmd/media info movie.mkv
go run ./media/cmd/media frame photo.png > frame.rgb
go run ./media/cmd/media audio movie.mkv > preview.pcm
go run ./media/cmd/media entries files.zip
go run ./media/cmd/media read files.zip 0 > first.bin
```
