package media

import (
	"context"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"time"
)

const mib = 1 << 20

func localFile(path string) (string, error) {
	file, err := filepath.Abs(path)
	if err != nil {
		return "", err
	}
	stat, err := os.Stat(file)
	if err != nil {
		return "", err
	}
	if !stat.Mode().IsRegular() {
		return "", errors.New("expected a regular local file")
	}
	return file, nil
}

// Capture only complete, successful results. Stop the producer on overflow
// before waiting, even if it would otherwise block on a full pipe.
func capture(ctx context.Context, limit int, binary string, args ...string) ([]byte, error) {
	ctx, cancel := context.WithTimeout(ctx, 30*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, binary, args...)
	out, err := cmd.StdoutPipe()
	if err != nil {
		return nil, err
	}
	if err := cmd.Start(); err != nil {
		return nil, err
	}
	data, err := io.ReadAll(io.LimitReader(out, int64(limit)+1))
	if len(data) > limit {
		err = fmt.Errorf("%s output exceeds %d bytes", binary, limit)
	}
	if err != nil {
		cancel()
	}
	exit := cmd.Wait()
	if err != nil {
		return nil, err
	}
	if ctx.Err() != nil {
		return nil, ctx.Err()
	}
	if exit != nil {
		return nil, fmt.Errorf("%s: %w", binary, exit)
	}
	return data, nil
}
