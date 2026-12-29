package main

import (
	"bytes"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"encoding/xml"
	"fmt"
	"image"
	"maps"
	"slices"
	"strconv"

	"github.com/jedib0t/go-pretty/v6/table"
	"github.com/jedib0t/go-pretty/v6/text"
	"github.com/makiuchi-d/gozxing"
	"github.com/makiuchi-d/gozxing/qrcode"
	"github.com/natalie-o-perret/libs/go/data"
	"github.com/natalie-o-perret/libs/go/data/anonymize"
	"github.com/natalie-o-perret/libs/go/data/barcode"
	libjson "github.com/natalie-o-perret/libs/go/data/json"
	"github.com/natalie-o-perret/libs/go/data/pretty"
	libtoml "github.com/natalie-o-perret/libs/go/data/toml"
	libxml "github.com/natalie-o-perret/libs/go/data/xml"
	libyaml "github.com/natalie-o-perret/libs/go/data/yaml"
	"github.com/pelletier/go-toml/v2"
	"go.yaml.in/yaml/v3"
)

func decode[T any](raw []byte, unmarshal func([]byte, any) error) func() T {
	return func() T { var x T; check(unmarshal(raw, &x)); return x }
}

func increment(v any) any {
	switch v := v.(type) {
	case int:
		return v + 1
	case map[string]any:
		out := make(map[string]any, len(v))
		for _, k := range slices.Sorted(maps.Keys(v)) {
			out[k] = increment(v[k])
		}
		return out
	case []any:
		out := make([]any, len(v))
		for i, x := range v {
			out[i] = increment(x)
		}
		return out
	default:
		return v
	}
}

func dataCases() {
	rows := make([]any, 16)
	ids := make([]any, len(rows))
	for i := range rows {
		rows[i] = map[string]any{"name": "task " + strconv.Itoa(i), "count": i}
		ids[i] = fmt.Sprintf("abcdef%026x", i%8)
	}
	compare("05", "Clone 16 ordered maps and increment integers", "Go sorted recursion", func() any {
		return must(data.Transform(rows, func(_ data.Path, v any) (any, error) {
			if n, ok := v.(int); ok {
				return n + 1, nil
			}
			return v, nil
		}))
	}, func() any { return increment(rows) })
	js := must(json.Marshal(rows))
	compare("06", "Decode 16 JSON objects", "encoding/json", decode[[]map[string]any](js, libjson.Unmarshal), decode[[]map[string]any](js, json.Unmarshal))
	y := must(yaml.Marshal(rows))
	compare("07", "Decode 16 YAML mappings", "yaml/v3", decode[[]map[string]any](y, libyaml.Unmarshal), decode[[]map[string]any](y, yaml.Unmarshal))
	tom := must(toml.Marshal(map[string]any{"task": rows}))
	compare("08", "Reformat 16 TOML tables", "go-toml/v2", func() []byte { return must(libtoml.Format(tom)) }, func() []byte { return must(toml.Marshal(decode[map[string]any](tom, toml.Unmarshal)())) })
	type tasks struct {
		Items []struct {
			Name  string `xml:"name"`
			Count int    `xml:"count"`
		} `xml:"task"`
	}
	var x bytes.Buffer
	x.WriteString("<tasks>")
	for i := range rows {
		fmt.Fprintf(&x, "<task><name>task %d</name><count>%d</count></task>", i, i)
	}
	x.WriteString("</tasks>")
	compare("09", "Decode 16 XML records", "encoding/xml", decode[tasks](x.Bytes(), libxml.Unmarshal), decode[tasks](x.Bytes(), xml.Unmarshal))
	compareAs("10", "Randomise 16 hex IDs (8 distinct)", "crypto/rand + hex map", func() []any {
		return must(anonymize.Identifiers(ids)).([]any)
	}, func() []any {
		replacements := make(map[string]string)
		result := make([]any, len(ids))
		for i, raw := range ids {
			id := raw.(string)
			if _, ok := replacements[id]; !ok {
				b := make([]byte, len(id)/2)
				must(rand.Read(b))
				replacements[id] = hex.EncodeToString(b)
			}
			result[i] = replacements[id]
		}
		return result
	}, func(v []any) any {
		for i, raw := range v {
			id := raw.(string)
			if len(must(hex.DecodeString(id))) != 16 || id == ids[i] || v[i%8] != id {
				panic("bad anonymisation")
			}
		}
		return len(v)
	})
	compare("11", "Render 16 rows as a two-column table", "go-pretty fixed schema", func() string {
		var b bytes.Buffer
		check(pretty.Render(&b, rows))
		return b.String()
	}, func() string {
		tw := table.NewWriter()
		tw.SetStyle(table.StyleRounded)
		tw.Style().Format.Header = text.FormatDefault
		tw.Style().Options.SeparateRows = true
		tw.AppendHeader(table.Row{"Count", "Name"})
		for _, row := range rows {
			m := row.(map[string]any)
			tw.AppendRow(table.Row{m["count"], m["name"]})
		}
		return tw.Render() + "\n"
	})
	const contents = "https://example.org/tasks/42"
	compare("12", "Encode a 192x192 QR image", "gozxing", func() image.Image {
		return must(barcode.Encode(contents, barcode.QRCode, 192, 192))
	}, func() image.Image {
		return must(qrcode.NewQRCodeWriter().EncodeWithoutHint(contents, gozxing.BarcodeFormat_QR_CODE, 192, 192))
	})
}
