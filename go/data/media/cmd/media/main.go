// Command media exposes the shared media and archive operations on stdout.
package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"strconv"

	"github.com/natalie-o-perret/libs/go/data/media"
)

var errUsage = errors.New("usage: media (info|frame|audio|entries) PATH | media read PATH INDEX")

func run(ctx context.Context, args []string) ([]byte, error) {
	if len(args) == 3 && args[0] == "read" {
		index, err := strconv.ParseUint(args[2], 10, 31)
		if err != nil {
			return nil, errUsage
		}
		return media.Read(ctx, args[1], int(index))
	}
	if len(args) != 2 {
		return nil, errUsage
	}
	switch args[0] {
	case "entries":
		entries, err := media.Entries(ctx, args[1])
		if err != nil {
			return nil, err
		}
		var out bytes.Buffer
		for _, e := range entries {
			fmt.Fprintf(&out, "%d\t%s\n", e.Size, e.Path)
		}
		return out.Bytes(), nil
	case "info", "frame", "audio":
		if os.Getenv("LIBS_PREVIEW") == "1" {
			data, err := media.Preview(ctx, args[0], args[1])
			if err != nil || len(data) != 0 {
				return data, err
			}
		}
		file, err := media.Open(ctx, args[1])
		if err != nil {
			return nil, err
		}
		switch args[0] {
		case "frame":
			return file.Frame(ctx)
		case "audio":
			return file.Audio(ctx)
		default:
			return json.Marshal(file.Info())
		}
	}
	return nil, errUsage
}

func main() {
	data, err := run(context.Background(), os.Args[1:])
	if err == nil {
		_, err = os.Stdout.Write(data)
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
