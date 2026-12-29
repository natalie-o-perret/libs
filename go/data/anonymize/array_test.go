package anonymize

import (
	"bytes"
	"testing"
)

func TestIdentifiersFlatAndMixed(t *testing.T) {
	const id = "abcd0123456789ff"
	source := bytes.NewReader(make([]byte, len(id)))
	inputs := []any{id, "text", id}
	result, err := identifiers(inputs, source)
	if err != nil {
		t.Fatal(err)
	}
	out := result.([]any)
	if out[0] == id || out[0] != out[2] || out[1] != "text" || inputs[0] != id {
		t.Fatal(out)
	}
	if _, err := identifiers(inputs, source); err == nil {
		t.Fatal("no randomness")
	}
	mixed := []any{id, map[string]any{"id": "abc", "value": "abc"}}
	result, err = identifiers(mixed, bytes.NewReader(make([]byte, 64)))
	if err != nil {
		t.Fatal(err)
	}
	obj := result.([]any)[1].(map[string]any)
	if obj["id"] == "abc" || obj["value"] != "abc" {
		t.Fatal(obj)
	}
	nilSlice, err := Identifiers([]any(nil))
	if err != nil || nilSlice.([]any) != nil {
		t.Fatal("nil slice changed")
	}
}
