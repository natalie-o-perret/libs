// Go workload comparisons. Each pair is checked before either side is timed.
package main

import (
	"fmt"
	"os"
	"path/filepath"
	"reflect"
	"runtime"
	"slices"
	"strconv"
	"strings"
	"time"
)

func must[T any](v T, err error) T { check(err); return v }
func check(err error) {
	if err != nil {
		panic(err)
	}
}
func tool(name string) string { return filepath.Join(os.Getenv("BENCH_BIN"), name) }
func enabled(id string) bool  { return len(os.Args) == 1 || slices.Contains(os.Args[1:], id) }
func group(first, last int) bool {
	for i := first; i <= last; i++ {
		if enabled(fmt.Sprintf("%02d", i)) {
			return true
		}
	}
	return false
}

func compare[T any](id, what, other string, left, right func() T) {
	compareAs(id, what, other, left, right, func(x T) any { return x })
}

func compareAs[T any](id, what, other string, left, right func() T, view func(T) any) {
	if !enabled(id) {
		return
	}
	a, b := view(left()), view(right())
	if !reflect.DeepEqual(a, b) {
		panic(fmt.Sprintf("%s %s: unequal outputs\n%.500v\n%.500v", id, what, a, b))
	}
	sides := [2]func() T{left, right}
	var counts [2]int
	for i, f := range sides {
		n := 1
		for {
			d := batch(n, f)
			// A single interruption can make a tiny batch appear slow.
			if d >= 3*time.Millisecond {
				d = min(d, batch(n, f))
			}
			if d >= 3*time.Millisecond {
				counts[i] = max(1, int(25*time.Millisecond*time.Duration(n)/d))
				break
			}
			n *= max(2, min(50, int(4*time.Millisecond/max(1, d))))
		}
	}
	var samples [2][]string
	for round := range 8 {
		for offset := range 2 {
			i := (round + offset) % 2
			elapsed := batch(counts[i], sides[i])
			samples[i] = append(samples[i], strconv.FormatFloat(float64(elapsed)/float64(counts[i]), 'f', 2, 64))
		}
	}
	fmt.Printf("%s\t%s\t%s\t%s\t%s\n", id, what, other, strings.Join(samples[0], ","), strings.Join(samples[1], ","))
}

func batch[T any](n int, f func() T) time.Duration {
	var out T
	start := time.Now()
	for range n {
		out = f()
	}
	elapsed := time.Since(start)
	runtime.KeepAlive(out)
	return elapsed
}

func main() {
	if len(os.Args) == 4 && os.Args[1] == "sftp-peer" {
		referenceSSH(os.Args[2], os.Args[3])
		return
	}
	if group(1, 4) {
		apiCases()
	}
	if group(5, 12) {
		dataCases()
	}
	if group(19, 30) {
		functionalCases()
	}
	if group(31, 34) {
		sqlCases()
	}
	if group(35, 40) {
		ftpCases()
	}
	if group(41, 49) {
		ircCases()
	}
	if group(50, 53) {
		sftpCases()
	}
	if group(54, 60) {
		torrentCases()
	}
}
