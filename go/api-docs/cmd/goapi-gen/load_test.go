package main

import (
	"os/exec"
	"reflect"
	"testing"

	"github.com/natalie-o-perret/libs/go/api-docs/openapi"
	"golang.org/x/tools/go/packages"
)

func TestLoadCurrentMatchesPackages(t *testing.T) {
	if _, err := exec.LookPath("gopackagesdriver"); err == nil {
		t.Skip("custom package driver intentionally uses go/packages")
	}
	t.Setenv("GOFLAGS", "")
	want, err := generateFixture(t, "basic")
	if err != nil {
		t.Fatal(err)
	}
	t.Chdir("testdata/basic")
	t.Setenv("GOARCH", "")
	t.Setenv("GOOS", "")
	t.Setenv("GOPACKAGESDRIVER", "")
	pkg := loadCurrent()
	if pkg == nil {
		t.Fatal("failed to load ordinary Go package")
	}
	got := &generator{
		components: map[string]openapi.Schema{},
		paths:      map[string]*openapi.PathItem{},
		doc:        openapi.Document{OpenAPI: "3.1.0", Info: openapi.Info{Title: "API", Version: "0.0.0"}},
	}
	if err := got.run([]*packages.Package{pkg}); err != nil {
		t.Fatal(err)
	}
	if !reflect.DeepEqual(got.doc, want.doc) {
		t.Fatalf("different schemas: %#v vs %#v", got.doc, want.doc)
	}
	t.Setenv("GOPACKAGESDRIVER", "custom-driver")
	if loadCurrent() != nil {
		t.Fatal("bypassed external driver")
	}
}
