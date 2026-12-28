package main

import (
	"net/http"
	"net/http/httptest"
	"testing"
)

func TestDocsAndAPIRoutes(t *testing.T) {
	router, err := newRouter()
	if err != nil {
		t.Fatal(err)
	}

	for _, tc := range []struct {
		path string
		want int
	}{
		{"/docs", http.StatusOK},
		{"/scalar.js", http.StatusOK},
		{"/openapi.json", http.StatusOK},
		{"/tasks?status=open", http.StatusOK},
		{"/tasks/1", http.StatusOK},
		{"/tasks/missing", http.StatusNotFound},
	} {
		t.Run(tc.path, func(t *testing.T) {
			rec := httptest.NewRecorder()
			router.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, tc.path, nil))
			if rec.Code != tc.want || rec.Body.Len() == 0 {
				t.Errorf("GET %s returned %d and %d bytes, want %d with a body", tc.path, rec.Code, rec.Body.Len(), tc.want)
			}
		})
	}
}
