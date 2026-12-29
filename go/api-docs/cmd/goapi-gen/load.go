package main

import (
	"bytes"
	"encoding/json"
	"go/ast"
	"go/importer"
	"go/parser"
	"go/token"
	"go/types"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"

	"golang.org/x/tools/go/packages"
)

// loadCurrent checks an ordinary Go package using one invocation of the Go
// command. Go selects the files and builds the dependency export data. Only
// the root AST and type information used by the generator are kept in memory.
// Delegate custom drivers, cgo, remapped imports and diagnostics to go/packages.
func loadCurrent() *packages.Package {
	if strings.Contains(os.Getenv("GOFLAGS"), "-overlay") || os.Getenv("GOPACKAGESDRIVER") != "" || os.Getenv("GOARCH") != "" || os.Getenv("GOOS") != "" {
		return nil
	}
	if _, err := exec.LookPath("gopackagesdriver"); err == nil {
		return nil
	}
	const fields = "ImportPath,Dir,GoFiles,CgoFiles,DepOnly,Export,ImportMap,Module"
	out, err := exec.Command("go", "list", "-deps", "-export", "-buildvcs=false", "-pgo=off", "-json="+fields, "--", ".").Output()
	if err != nil {
		return nil
	}
	type item struct {
		ImportPath, Dir, Export string
		GoFiles, CgoFiles       []string
		DepOnly                 bool
		ImportMap               map[string]string
		Module                  *struct{ GoVersion string }
	}
	var root item
	dec := json.NewDecoder(bytes.NewReader(out))
	exports := make(map[string]string)
	for dec.More() {
		var pkg item
		if dec.Decode(&pkg) != nil {
			return nil
		}
		if pkg.DepOnly {
			exports[pkg.ImportPath] = pkg.Export
		} else {
			root = pkg
		}
	}
	if len(root.GoFiles) == 0 || len(root.CgoFiles) != 0 || len(root.ImportMap) != 0 || root.Module == nil || root.Module.GoVersion == "" {
		return nil
	}
	fs := token.NewFileSet()
	files := make([]*ast.File, 0, len(root.GoFiles))
	for _, name := range root.GoFiles {
		file, err := parser.ParseFile(fs, filepath.Join(root.Dir, name), nil, parser.SkipObjectResolution)
		if err != nil {
			return nil
		}
		files = append(files, file)
	}
	cfg := types.Config{
		Sizes:     types.SizesFor("gc", runtime.GOARCH),
		GoVersion: "go" + root.Module.GoVersion,
		Importer: importer.ForCompiler(fs, "gc", func(path string) (io.ReadCloser, error) {
			return os.Open(exports[path])
		}),
	}
	info := &types.Info{Types: map[ast.Expr]types.TypeAndValue{}, Uses: map[*ast.Ident]types.Object{}}
	if _, err := cfg.Check(root.ImportPath, fs, files, info); err != nil {
		return nil
	}
	return &packages.Package{Syntax: files, TypesInfo: info}
}
