package main

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"

	"github.com/natalie-o-perret/libs/go/api-docs/openapi"
	"github.com/natalie-o-perret/libs/go/api-docs/ui/scalar"
	scalarAssets "github.com/natalie-o-perret/libs/go/api-docs/ui/scalar/assets"
	"github.com/natalie-o-perret/libs/go/api-docs/ui/swagger"
	swaggerAssets "github.com/natalie-o-perret/libs/go/api-docs/ui/swagger/assets"
)

type taskQuery struct {
	ID     string `path:"id"`
	Limit  int    `query:"limit" required:"true"`
	Offset int    `query:"offset" required:"true"`
	Order  string `query:"order" required:"true"`
}

type response struct {
	Status                    int
	ContentType, CacheControl string
	Body                      []byte
}

func get(path string, h http.Handler) func() response {
	req := httptest.NewRequest(http.MethodGet, path, nil)
	return func() response {
		w := httptest.NewRecorder()
		h.ServeHTTP(w, req)
		if w.Code != 200 {
			panic(w.Body.String())
		}
		return response{w.Code, w.Header().Get("Content-Type"), w.Header().Get("Cache-Control"), w.Body.Bytes()}
	}
}

func apiCases() {
	api := openapi.New(openapi.Info{Title: "Tasks", Version: "1"})
	openapi.GETWithInput(api, "/tasks/{id}", func(_ *http.Request, in *taskQuery) (*taskQuery, error) { return in, nil })
	mux := http.NewServeMux()
	mux.HandleFunc("GET /tasks/{id}", func(w http.ResponseWriter, r *http.Request) {
		args := r.URL.Query()
		q := taskQuery{r.PathValue("id"), must(strconv.Atoi(args.Get("limit"))), must(strconv.Atoi(args.Get("offset"))), args.Get("order")}
		if q.ID == "" || q.Order == "" {
			panic("missing input")
		}
		w.Header().Set("Content-Type", "application/json")
		check(json.NewEncoder(w).Encode(q))
	})
	const path = "/tasks/abc?limit=15&offset=2&order=asc"
	compare("01", "GET path and three query fields to JSON", "net/http ServeMux", get(path, api), get(path, mux))
	if enabled("02") {
		snapshot()
	}
	static := func(path, mime string, asset []byte) http.Handler {
		mux := http.NewServeMux()
		mux.HandleFunc("GET "+path, func(w http.ResponseWriter, _ *http.Request) {
			w.Header().Set("Content-Type", mime)
			w.Header().Set("Cache-Control", "public, max-age=31536000, immutable")
			must(w.Write(asset))
		})
		return mux
	}
	compare("03", "Serve embedded Scalar JS in memory", "net/http ServeMux", get("/scalar.js", must(scalar.New())), get("/scalar.js", static("/scalar.js", "application/javascript", scalarAssets.ScalarJS)))
	compare("04", "Serve embedded Swagger CSS in memory", "net/http ServeMux", get("/swagger-ui.css", must(swagger.New())), get("/swagger-ui.css", static("/swagger-ui.css", "text/css; charset=utf-8", swaggerAssets.CSS)))
}

func snapshot() {
	dir := must(os.MkdirTemp("", "spec"))
	defer os.RemoveAll(dir)
	run := func(binary, file string, args ...string) func() []byte {
		return func() []byte {
			cmd := exec.Command(tool(binary), args...)
			cmd.Dir = "fixture"
			if out, err := cmd.CombinedOutput(); err != nil {
				panic(string(out) + err.Error())
			}
			return must(os.ReadFile(filepath.Join(dir, file)))
		}
	}
	// The spec dialects differ. Check the shared API surface and resolve
	// both schema references instead of comparing the surrounding envelopes.
	surface := func(raw []byte) any {
		var doc map[string]any
		check(json.Unmarshal(raw, &doc))
		op := doc["paths"].(map[string]any)["/status"].(map[string]any)["get"].(map[string]any)
		out := op["responses"].(map[string]any)["200"].(map[string]any)
		var schemas map[string]any
		if doc["openapi"] == "3.1.0" {
			schemas = doc["components"].(map[string]any)["schemas"].(map[string]any)
			out = out["content"].(map[string]any)["application/json"].(map[string]any)
		} else {
			schemas = doc["definitions"].(map[string]any)
		}
		name := filepath.Base(out["schema"].(map[string]any)["$ref"].(string))
		props := schemas[name].(map[string]any)["properties"].(map[string]any)
		info := doc["info"].(map[string]any)
		return []any{info["title"], info["version"], op["summary"], props["name"].(map[string]any)["type"]}
	}
	compareAs("02", "CLI generate and read one GET spec (3.1 vs 2.0)", "swag", run("goapi-gen", "goapi-gen.json", "-out", filepath.Join(dir, "goapi-gen.json"), "."), run("swag", "swagger.json", "init", "-q", "--outputTypes", "json", "-o", dir), surface)
}
